#include "llama.h"
#include <jni.h>
#include <vector>
#include <memory>
#include <string>
#include <mutex>

static std::string generate(const char * path, const std::string &prompt) {
    static std::once_flag once;
    std::call_once(once, []{ llama_backend_init(); });
    auto mp = llama_model_default_params();
    mp.n_gpu_layers = 0;
    std::unique_ptr<llama_model, decltype(&llama_model_free)> model(
        llama_model_load_from_file(path,mp), llama_model_free);
    if (!model) return {};
    auto cp = llama_context_default_params();
    cp.n_ctx = 1024;
    cp.n_batch = 512;
    cp.n_threads = cp.n_threads_batch = 4;
    std::unique_ptr<llama_context, decltype(&llama_free)> ctx(
        llama_init_from_model(model.get(),cp), llama_free);
    if (!ctx) return {};
    const auto * vocab = llama_model_get_vocab(model.get());
    std::vector<llama_token> tokens(512);
    int n = llama_tokenize(vocab,prompt.data(),prompt.size(),tokens.data(),tokens.size(),false,true);
    if (n <= 0) return {};
    auto batch = llama_batch_get_one(tokens.data(),n);
    std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)> sampler(
        llama_sampler_init_greedy(),llama_sampler_free);
    std::vector<llama_token> answer;
    answer.reserve(128);
    for (int i=0;i<128;i++) {
        if (llama_decode(ctx.get(),batch)) return {};
        const auto next = llama_sampler_sample(sampler.get(),ctx.get(),-1);
        if (llama_vocab_is_eog(vocab,next)) break;
        answer.push_back(next);
        batch = llama_batch_get_one(&answer.back(),1);
    }
    if (answer.empty()) return {};
    std::vector<char> text(8192);
    int size=llama_detokenize(vocab,answer.data(),answer.size(),text.data(),text.size(),true,false);
    return size>0 ? std::string(text.data(),size) : std::string();
}

extern "C" JNIEXPORT jbyteArray JNICALL
Java_com_example_rally_1mobile_LocalCoach_infer(JNIEnv *env,jobject,jstring file,jbyteArray input) {
    const auto len=env->GetArrayLength(input);
    if(len>8192) return nullptr;
    std::string prompt(len,'\0');
    env->GetByteArrayRegion(input,0,len,reinterpret_cast<jbyte*>(prompt.data()));
    const char* path=env->GetStringUTFChars(file,nullptr);
    if (!path) return nullptr;
    std::string answer;
    try { answer=generate(path,prompt); } catch (...) {}
    env->ReleaseStringUTFChars(file,path);
    if(answer.empty()) return nullptr;
    auto bytes=env->NewByteArray(answer.size());
    if(bytes) env->SetByteArrayRegion(bytes,0,answer.size(),reinterpret_cast<const jbyte*>(answer.data()));
    return bytes;
}

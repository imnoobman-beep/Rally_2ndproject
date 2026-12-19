#include <jni.h>
#include <android/asset_manager_jni.h>
#include <android/log.h>
#include <memory>
#include <cmath>
#include <net.h>
#include <gpu.h>

// Each handle is owned by one PoseDetector on the analysis worker.
extern "C" JNIEXPORT jlong JNICALL
Java_com_example_rally_1mobile_VulkanPose_create(JNIEnv* env, jobject, jobject assets) {
    auto manager = AAssetManager_fromJava(env, assets);
    if (!manager || ncnn::get_gpu_count() < 1) return 0;
    auto net = std::make_unique<ncnn::Net>();
    net->opt.num_threads = 3;
    net->opt.use_vulkan_compute = true;
    net->opt.use_fp16_arithmetic = false;
    net->opt.use_fp16_storage = true;
    net->opt.use_fp16_packed = true;
    net->opt.use_packing_layout = true;
    net->set_vulkan_device(ncnn::get_default_gpu_index());
    if (!net->vulkan_device() || net->load_param(manager, "rally.ncnn.param") ||
        net->load_model(manager, "rally.ncnn.bin") || !net->opt.use_vulkan_compute) return 0;
    __android_log_print(ANDROID_LOG_INFO, "RallyGpu", "Vulkan device: %s", ncnn::get_gpu_info().device_name());
    return reinterpret_cast<jlong>(net.release());
}

extern "C" JNIEXPORT jfloatArray JNICALL
Java_com_example_rally_1mobile_VulkanPose_predict(JNIEnv* env, jobject, jlong handle, jfloatArray input) {
    auto net = reinterpret_cast<ncnn::Net*>(handle);
    if (!net || env->GetArrayLength(input) != 3*640*640) return nullptr;
    ncnn::Mat pixels(640,640,3);
    if (pixels.empty()) return nullptr;
    env->GetFloatArrayRegion(input, 0, 3*640*640, static_cast<float*>(pixels.data));
    auto ex = net->create_extractor();
    // Decode the three YOLO11 pose heads directly to avoid Vulkan constant broadcasting.
    ncnn::Mat boxes, scores, pose;
    if (ex.input("in0", pixels) || ex.extract("306", boxes) ||
        ex.extract("337", scores) || ex.extract("356", pose)) return nullptr;
    for (auto m : {&boxes,&scores,&pose})
        if (m->w!=8400 || m->elemsize!=4 || m->elempack!=1) return nullptr;
    if (boxes.h!=64 || scores.h!=1 || pose.h!=51) return nullptr;
    ncnn::Mat out(8400,56);
    if (out.empty()) return nullptr;
    out.fill(0.f);
    auto sigmoid=[](float v){return 1.f/(1.f+std::exp(-v));};
    for(int i=0;i<8400;++i) {
        float prob=sigmoid(scores.row(0)[i]);
        out.row(4)[i]=prob;
        if(prob<0.35f) continue;
        int stride=i<6400?8:i<8000?16:32;
        int idx=i-(i<6400?0:i<8000?6400:8000);
        int x=idx%(640/stride), y=idx/(640/stride);
        float dist[4];
        for(int j=0;j<4;j++) {
            float sum=0, weighted=0, peak=boxes.row(j*16)[i];
            for(int k=1;k<16;k++) peak=std::fmax(peak,boxes.row(j*16+k)[i]);
            for(int k=0;k<16;k++) {
                float w=std::exp(boxes.row(j*16+k)[i]-peak);
                sum+=w;
                weighted+=w*k;
            }
            dist[j]=weighted/sum;
        }
        out.row(0)[i]=(x+0.5f+(dist[2]-dist[0])*0.5f)*stride;
        out.row(1)[i]=(y+0.5f+(dist[3]-dist[1])*0.5f)*stride;
        out.row(2)[i]=(dist[0]+dist[2])*stride;
        out.row(3)[i]=(dist[1]+dist[3])*stride;
        for(int j=0;j<51;j+=3) {
            out.row(5+j)[i]=(pose.row(j)[i]*2+x)*stride;
            out.row(6+j)[i]=(pose.row(j+1)[i]*2+y)*stride;
            out.row(7+j)[i]=sigmoid(pose.row(j+2)[i]);
        }
    }
    jfloatArray result = env->NewFloatArray(56*8400);
    if (result) env->SetFloatArrayRegion(result, 0, 56*8400, static_cast<const float*>(out.data));
    return result;
}

extern "C" JNIEXPORT void JNICALL
Java_com_example_rally_1mobile_VulkanPose_destroy(JNIEnv*, jobject, jlong handle) {
    delete reinterpret_cast<ncnn::Net*>(handle);
}

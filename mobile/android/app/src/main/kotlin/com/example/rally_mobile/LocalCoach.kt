package com.example.rally_mobile

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.HttpsURLConnection

class LocalCoach(context: Context, messenger: BinaryMessenger) {
    private val file = File(context.noBackupFilesDir, "coach-q3-17.gguf")
    private val channel = MethodChannel(messenger, "rally/coach")
    private val main = Handler(Looper.getMainLooper())
    @Volatile private var closed = false
    private external fun infer(path: String, prompt: ByteArray): ByteArray?

    companion object {
        private const val SIZE = 1834426016L
        private const val SHA = "061b54daade076b5d3362dac252678d17da8c68f07560be70818cace6590cb1a"
        private const val SOURCE = "https://huggingface.co/Qwen/Qwen3-1.7B-GGUF/resolve/90862c4b9d2787eaed51d12237eafdfe7c5f6077/Qwen3-1.7B-Q8_0.gguf"
        private val busy = AtomicBoolean()
        private val worker = Executors.newSingleThreadExecutor()
    }

    init {
        channel.setMethodCallHandler { call, result ->
            val supported = Build.VERSION.SDK_INT >= 26 && android.os.Process.is64Bit() &&
                Build.SUPPORTED_ABIS.firstOrNull() == "arm64-v8a"
            if (call.method == "status") {
                result.success(if (!supported) "unsupported" else if (file.length()==SIZE) "ready" else "download")
            } else if (!supported || call.method != "generate") {
                result.notImplemented()
            } else if (!busy.compareAndSet(false,true)) {
                result.error("busy","busy",null)
            } else {
                val prompt = call.argument<String>("prompt").orEmpty()
                val install = call.argument<Boolean>("install")==true
                worker.execute {
                    try {
                        if (file.length()!=SIZE) {
                            check(install)
                            download()
                        }
                        check(!closed)
                        main.post { if(!closed) channel.invokeMethod("progress",101) }
                        System.loadLibrary("rally_coach")
                        val output = checkNotNull(infer(file.path,prompt.toByteArray())).decodeToString()
                        main.post { if(!closed) result.success(output) }
                    } catch(e: Throwable) {
                        if(e !is Exception && e !is LinkageError) throw e
                        main.post { if(!closed) result.error(if(file.length()==SIZE) "infer" else "install",e.javaClass.simpleName,null) }
                    } finally { busy.set(false) }
                }
            }
        }
    }

    private fun download() {
        val tmp = File(file.parentFile,"coach-q3-17.part")
        val digest=MessageDigest.getInstance("SHA-256")
        val conn=URL(SOURCE).openConnection() as HttpsURLConnection
        try {
            conn.connectTimeout=20000
            conn.readTimeout=45000
            check(conn.responseCode==200)
            var count=0L
            var last=-1
            conn.inputStream.use { input ->
                tmp.outputStream().use { output ->
                    val buffer=ByteArray(128*1024)
                    while (true) {
                        check(!closed)
                        val n=input.read(buffer)
                        if(n<0) break
                        count+=n
                        check(count<=SIZE)
                        digest.update(buffer,0,n)
                        output.write(buffer,0,n)
                        val percent=(100*count/SIZE).toInt()
                        if(percent!=last) {
                            last=percent
                            main.post { if(!closed) channel.invokeMethod("progress",percent) }
                        }
                    }
                }
            }
            check(count==SIZE && digest.digest().joinToString("") { "%02x".format(it) }==SHA)
            check(tmp.renameTo(file))
        } finally {
            conn.disconnect()
            tmp.delete()
        }
    }
    fun close() {
        closed=true
        channel.setMethodCallHandler(null)
    }
}

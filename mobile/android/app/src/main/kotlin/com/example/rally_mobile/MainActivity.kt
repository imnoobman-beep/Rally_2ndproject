package com.example.rally_mobile

import io.flutter.embedding.android.FlutterActivity

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val model = lazy { PoseDetector(applicationContext) }

    private val detector get() = model.value

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "rally/pose").setMethodCallHandler { call, result ->
            if (call.method !in listOf("frame", "sample", "preview", "release")) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")!!
            val ms = call.argument<Number>("ms")!!.toLong()
            worker.execute {
                try {
                    val data = detector.frame(path, ms, call.method)
                    runOnUiThread { result.success(data) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("pose", "Frame analysis failed", null) }
                }
            }
        }
    }

    override fun onDestroy() {
        worker.execute { if (model.isInitialized()) detector.close() }
        worker.shutdown()
        super.onDestroy()
    }
}

package com.example.rally_mobile

import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.File
import io.flutter.embedding.android.FlutterActivity

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    // Access only on worker so switching backends cannot race an inference.
    private var fallbackAllowed = false
    private var model: PoseDetector? = null
    private val detector get() = model ?: PoseDetector(applicationContext).also { model = it }


    private var permissionReply: MethodChannel.Result? = null

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 717) {
            permissionReply?.success(results.firstOrNull() == 0)
            permissionReply = null
        }
    }

    private var coach: LocalCoach? = null
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        NaverLoginBridge(this, engine.dartExecutor.binaryMessenger)
        MethodChannel(engine.dartExecutor.binaryMessenger, "rally/score_photo").setMethodCallHandler { call, result ->
            if (call.method != "recognize") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val image = when (val photo = call.arguments) {
                    is String -> InputImage.fromFilePath(applicationContext, Uri.fromFile(File(photo)))
                    is ByteArray -> {
                        val bitmap = BitmapFactory.decodeByteArray(photo, 0, photo.size)
                            ?: throw IllegalArgumentException("Invalid score photo")
                        InputImage.fromBitmap(bitmap, 0)
                    }
                    else -> throw IllegalArgumentException("Missing score photo")
                }
                val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                recognizer.process(image).addOnCompleteListener { task ->
                    recognizer.close()
                    if (task.isSuccessful) result.success(task.result.text)
                    else result.error("ocr", task.exception?.message, null)
                }
            } catch (error: Exception) {
                result.error("image", error.message, null)
            }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "rally/club_proximity").setMethodCallHandler { call, result ->
            when (call.method) {
                "androidSdk" -> result.success(Build.VERSION.SDK_INT)
                "bluetoothSettings", "locationSettings" -> {
                    try {
                        val action = if (call.method == "bluetoothSettings")
                            android.provider.Settings.ACTION_BLUETOOTH_SETTINGS
                        else android.provider.Settings.ACTION_LOCATION_SOURCE_SETTINGS
                        startActivity(Intent(action))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
        coach = LocalCoach(applicationContext,engine.dartExecutor.binaryMessenger)
        MethodChannel(engine.dartExecutor.binaryMessenger, "rally/background").setMethodCallHandler { call, result ->
            val service = Intent(this, AnalysisService::class.java)
            when (call.method) {
                "permission" -> {
                    val permission = "android.permission.POST_NOTIFICATIONS"
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(permission) != 0) {
                        permissionReply = result
                        requestPermissions(arrayOf(permission), 717)
                    } else result.success(true)
                }
                "start" -> {
                    if (Build.VERSION.SDK_INT >= 26) startForegroundService(service) else startService(service)
                    result.success(null)
                }
                "progress" -> {
                    AnalysisService.active?.update((call.arguments as Number).toInt())
                    result.success(null)
                }
                "finish" -> {
                    AnalysisService.active?.finish(call.arguments as String?) ?: stopService(service)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "rally/pose").setMethodCallHandler { call, result ->
            if (call.method == "backend" || call.method == "configure") {
                val accelerated = call.argument<Boolean>("accelerated") == true
                val lite = !accelerated && call.argument<Boolean>("lite") == true
                worker.execute {
                    fallbackAllowed = call.method == "configure"
                    if (fallbackAllowed && model != null && (model?.accelerated == true) == accelerated && (model?.lite == true) == lite) {
                        runOnUiThread { result.success(accelerated) }
                        return@execute
                    }
                    try {
                        model?.close()
                        model = null
                        model = PoseDetector(applicationContext, accelerated,
                            call.argument<Boolean>("sequential") ?: fallbackAllowed, !fallbackAllowed,
                            call.argument<Boolean>("parallel") ?: fallbackAllowed, lite)
                        runOnUiThread { result.success(accelerated) }
                    } catch (e: Throwable) {
                        if (e !is Exception && e !is LinkageError) throw e
                        model = null
                        if (fallbackAllowed && accelerated) {
                            runOnUiThread { result.success(false) }
                        } else runOnUiThread { result.error("backend", e.message, null) }
                    }
                }
                return@setMethodCallHandler
            }
            if (call.method == "readTiming") {
                worker.execute {
                    val elapsed = detector.readNanos
                    runOnUiThread { result.success(elapsed) }
                }
                return@setMethodCallHandler
            }
            if (call.method == "timing") {
                worker.execute {
                    val elapsed = detector.inferenceNanos
                    detector.resetTiming()
                    runOnUiThread { result.success(elapsed) }
                }
                return@setMethodCallHandler
            }
            if (call.method !in listOf("frame", "sample", "preview", "release")) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")!!
            val ms = call.argument<Number>("ms")!!.toLong()
            worker.execute {
                try {
                    val data = try {
                        detector.frame(path, ms, call.method, call.argument<Number>("nextMs")?.toLong())
                    } catch (e: IllegalStateException) {
                        if (!fallbackAllowed || model?.accelerated != true) throw e
                        model?.close()
                        model = null
                        android.util.Log.w("RallyGpu", "Retrying on CPU", e)
                        detector.frame(path, ms, call.method, call.argument<Number>("nextMs")?.toLong())
                    }
                    runOnUiThread { result.success(data) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("pose", e.message, null) }
                }
            }
        }
    }

    override fun onDestroy() {
        stopService(Intent(this, AnalysisService::class.java))
        worker.execute { model?.close() }
        coach?.close()
        worker.shutdown()
        super.onDestroy()
    }
}

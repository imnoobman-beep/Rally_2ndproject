package com.example.rally_mobile

import android.content.Context
import android.graphics.*
import android.media.MediaMetadataRetriever
import android.net.Uri
import ai.onnxruntime.*
import java.io.ByteArrayOutputStream
import java.nio.FloatBuffer

class PoseDetector(private val context: Context) {
    private val env = OrtEnvironment.getEnvironment()
    private val session = OrtSession.SessionOptions().use { options ->
        options.setIntraOpNumThreads(3)
        env.createSession(context.assets.open("pose.onnx").use { it.readBytes() }, options)
    }

    private var active: MediaMetadataRetriever? = null
    private var activePath: String? = null

    private fun releaseVideo() {
        active?.release()
        active = null
        activePath = null
    }

    fun close() {
        releaseVideo()
        session.close()
    }

    fun frame(path: String, ms: Long, mode: String): Map<String, Any> {
        if (mode == "release") {
            if (activePath == path) releaseVideo()
            return emptyMap()
        }
        if (activePath != path) releaseVideo()
        val retriever = active ?: MediaMetadataRetriever()
        val source = try {
            if (active == null) {
                if (path.startsWith("content:")) retriever.setDataSource(context, Uri.parse(path))
                else retriever.setDataSource(path)
                activePath = path
                active = retriever
            }
            val end = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
            val time = ms.coerceIn(0L, ((end ?: ms + 1) - 1).coerceAtLeast(0L))
            requireNotNull(retriever.getFrameAtTime(time * 1000, MediaMetadataRetriever.OPTION_CLOSEST))
        } finally {
            if (active == null) retriever.release()
            else if (mode != "sample") releaseVideo()
        }
        if (mode == "preview") {
            val bytes = ByteArrayOutputStream()
            source.compress(Bitmap.CompressFormat.JPEG, 90, bytes)
            val ratio = source.width.toDouble() / source.height
            source.recycle()
            return mapOf("image" to bytes.toByteArray(), "ratio" to ratio)
        }
        val size = 640
        val scale = size.toFloat() / maxOf(source.width, source.height)
        val dx = (size - source.width * scale) / 2
        val dy = (size - source.height * scale) / 2
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.rgb(114, 114, 114))
        canvas.drawBitmap(source, null, RectF(dx, dy, size - dx, size - dy), Paint(Paint.FILTER_BITMAP_FLAG))
        source.recycle()
        val area = size * size
        val pixels = IntArray(area)
        bitmap.getPixels(pixels, 0, size, 0, 0, size, size)
        val input = FloatArray(area * 3)
        for (i in pixels.indices) {
            input[i] = Color.red(pixels[i]) / 255f
            input[i + area] = Color.green(pixels[i]) / 255f
            input[i + 2 * area] = Color.blue(pixels[i]) / 255f
        }
        val boxes = OnnxTensor.createTensor(env, FloatBuffer.wrap(input), longArrayOf(1,3,640,640)).use { tensor ->
            session.run(mapOf("images" to tensor)).use { result ->
                @Suppress("UNCHECKED_CAST")
                val rows = (result[0].value as Array<Array<FloatArray>>)[0]
                selectPeople(rows)
            }
        }
        if (mode == "sample") {
            bitmap.recycle()
            return mapOf("feet" to boxes.map {
                listOf((it.x - dx).toDouble() / (size - 2*dx), (it.y - dy).toDouble() / (size - 2*dy))
            })
        }
        val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.CYAN
            style = Paint.Style.STROKE
            strokeWidth = 2f
        }
        boxes.forEach { canvas.drawRect(it.box, pen) }
        val crop = Bitmap.createBitmap(bitmap, dx.toInt(), dy.toInt(),
            size - 2 * dx.toInt(), size - 2 * dy.toInt())
        val bytes = ByteArrayOutputStream()
        crop.compress(Bitmap.CompressFormat.JPEG, 92, bytes)
        crop.recycle()
        if (crop !== bitmap) bitmap.recycle()
        return mapOf("count" to boxes.size, "image" to bytes.toByteArray())
    }

    // YOLO11 pose output: center x/y, width, height, confidence, 17 keypoints.
    private data class Person(val box: RectF, val x: Float, val y: Float)

    private fun selectPeople(rows: Array<FloatArray>): List<Person> {
        val kept = mutableListOf<Person>()
        val candidates = rows[4].indices.filter { rows[4][it] >= 0.35f }.sortedByDescending { rows[4][it] }
        for (i in candidates) {
            val x = rows[0][i]
            val y = rows[1][i]
            val w = rows[2][i] / 2
            val h = rows[3][i] / 2
            val box = RectF(x-w, y-h, x+w, y+h)
            if (box.isEmpty) continue
            if (kept.none { person ->
                val other = person.box
                val overlap = RectF()
                if (!overlap.setIntersect(box, other)) false else {
                    val area = overlap.width() * overlap.height()
                    area / (4*w*h + other.width()*other.height() - area) > 0.45f
                }
            }) {
                val ankles = rows[52][i] >= 0.4f && rows[55][i] >= 0.4f
                val footX = if (ankles) (rows[50][i] + rows[53][i]) / 2 else x
                val footY = if (ankles) maxOf(rows[51][i], rows[54][i]) else box.bottom
                kept.add(Person(box, footX, footY))
            }
        }
        return kept
    }
}

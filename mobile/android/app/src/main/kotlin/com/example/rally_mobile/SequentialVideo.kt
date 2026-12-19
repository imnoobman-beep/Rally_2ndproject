package com.example.rally_mobile

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageFormat
import android.media.*
import android.net.Uri
import android.os.SystemClock

// One forward-only reader per tracking run. Preview and random access use the retriever.
internal class SequentialVideo(context: Context, path: String) : AutoCloseable {
    private val extractor = MediaExtractor()
    private val codec: MediaCodec
    private val info = MediaCodec.BufferInfo()
    private var inputDone = false
    private var outputDone = false
    private var previous = -1
    private var pts = Long.MIN_VALUE
    private var requested = -1L

    init {
        var created: MediaCodec? = null
        try {
            if (path.startsWith("content:")) extractor.setDataSource(context, Uri.parse(path), null)
            else extractor.setDataSource(path)
            val track = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
            }
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            // Preserve retriever orientation for rotated phone videos via fallback.
            require(!format.containsKey("rotation-degrees") || format.getInteger("rotation-degrees") == 0)
            format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            codec = MediaCodec.createDecoderByType(requireNotNull(format.getString(MediaFormat.KEY_MIME)))
            created = codec
            codec.configure(format, null, null, 0)
            codec.start()
            android.util.Log.i("RallyCodec", codec.name)
        } catch (e: Exception) {
            created?.release()
            extractor.release()
            throw e
        }
    }

    fun read(ms: Long): Bitmap {
        require(ms > requested)
        requested = ms
        val target = ms * 1000
        val deadline = SystemClock.elapsedRealtime() + 4000
        while (!outputDone && pts < target) {
            check(SystemClock.elapsedRealtime() < deadline) { "Decoder timed out" }
            var fed = false
            if (!inputDone) {
                val i = codec.dequeueInputBuffer(0)
                if (i >= 0) {
                    val buffer = requireNotNull(codec.getInputBuffer(i))
                    val size = extractor.readSampleData(buffer, 0)
                    if (size < 0) {
                        codec.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        codec.queueInputBuffer(i, 0, size, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                    fed = true
                }
            }
            val index = codec.dequeueOutputBuffer(info, if (fed) 0L else 2000L)
            if (index < 0) continue
            outputDone = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
            if (info.size == 0) {
                codec.releaseOutputBuffer(index, false)
                continue
            }
            val next = info.presentationTimeUs
            // Keep one frame on either side of the target, like OPTION_CLOSEST.
            val usePrevious = previous >= 0 && next >= target && target - pts <= next - target
            val result = if (usePrevious) bitmap(previous) else null
            if (previous >= 0) codec.releaseOutputBuffer(previous, false)
            previous = index
            pts = next
            if (result != null) return result
        }
        check(previous >= 0 && target - pts < 250000)
        return bitmap(previous)
    }

    private fun bitmap(index: Int): Bitmap = requireNotNull(codec.getOutputImage(index)).use { image ->
        require(image.format == ImageFormat.YUV_420_888)
        val rect = image.cropRect
        val scale = minOf(1.0, 640.0 / maxOf(rect.width(), rect.height()))
        val w = maxOf(1, (rect.width()*scale + .5).toInt())
        val h = maxOf(1, (rect.height()*scale + .5).toInt())
        val pixels = IntArray(w*h)
        val planes = image.planes
        val buffers = planes.map { it.buffer }
        val strides = planes.map { it.rowStride }
        val steps = planes.map { it.pixelStride }
        val offsets = buffers.map { it.position() }
        val columns = IntArray(w) { rect.left + ((it+.5)*rect.width()/w).toInt() }
        for (y in 0 until h) {
            val sy = rect.top + ((y+.5)*rect.height()/h).toInt()
            val l = offsets[0] + sy*strides[0]
            val u = offsets[1] + sy/2*strides[1]
            val v = offsets[2] + sy/2*strides[2]
            for (x in 0 until w) {
                val sx = columns[x]
                val lum = 298*((buffers[0].get(l+sx*steps[0]).toInt() and 255)-16)+128
                val cb = (buffers[1].get(u+sx/2*steps[1]).toInt() and 255)-128
                val cr = (buffers[2].get(v+sx/2*steps[2]).toInt() and 255)-128
                val r = ((lum+409*cr) shr 8).coerceIn(0,255)
                val g = ((lum-100*cb-208*cr) shr 8).coerceIn(0,255)
                val b = ((lum+516*cb) shr 8).coerceIn(0,255)
                pixels[y*w+x] = (255 shl 24) or (r shl 16) or (g shl 8) or b
            }
        }
        Bitmap.createBitmap(pixels,w,h,Bitmap.Config.ARGB_8888)
    }

    override fun close() {
        try { codec.release() } finally { extractor.release() }
    }
}

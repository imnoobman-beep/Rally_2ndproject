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
    private var shuttle: ShuttleTracker? = ShuttleTracker()
    private val rotation: Int
    fun takeShuttle() = shuttle?.take()?.map { point ->
        val x=point[1].toDouble()
        val y=point[2].toDouble()
        val (u,v)=when(rotation) {
            90 -> 1.0-y to x
            180 -> 1.0-x to 1.0-y
            270 -> y to 1.0-x
            else -> x to y
        }
        listOf(point[0],u,v,point[3],point[4])
    }

    private fun inspect(index: Int, ms: Long) {
        val tracker=shuttle ?: return
        try {
            // The codec owns this image until the output buffer is released or reacquired.
            val image=codec.getOutputImage(index) ?: return
            val plane=image.planes[0]
            val rect=image.cropRect
            val offset=plane.buffer.position()+rect.top*plane.rowStride+rect.left*plane.pixelStride
            tracker.feed(ms,plane.buffer,offset,plane.rowStride,plane.pixelStride,rect.width(),rect.height())
        } catch (e: RuntimeException) {
            shuttle=null
            android.util.Log.w("RallyCodec","Shuttle analysis unavailable",e)
        }
    }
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
            // Work in decoder coordinates, then rotate the pose bitmap and trace together.
            rotation = if(format.containsKey("rotation-degrees")) format.getInteger("rotation-degrees") else 0
            require(rotation in listOf(0,90,180,270))
            if(rotation!=0) format.setInteger("rotation-degrees",0)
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
            inspect(index, next / 1000)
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
        val raw=Bitmap.createBitmap(pixels,w,h,Bitmap.Config.ARGB_8888)
        if(rotation==0) raw else {
            val transform=android.graphics.Matrix().apply { setRotate(rotation.toFloat()) }
            Bitmap.createBitmap(raw,0,0,w,h,transform,false).also { if(it!==raw)raw.recycle() }
        }
    }

    override fun close() {
        try { codec.release() } finally { extractor.release() }
    }
}

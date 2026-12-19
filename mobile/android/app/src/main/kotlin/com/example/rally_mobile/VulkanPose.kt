package com.example.rally_mobile

import android.content.res.AssetManager

class VulkanPose(assets: AssetManager) {
    private external fun create(assets: AssetManager): Long
    private external fun predict(handle: Long, input: FloatArray): FloatArray?
    private external fun destroy(handle: Long)

    private val handle: Long
    init {
        System.loadLibrary("rally_gpu")
        handle = create(assets)
        check(handle != 0L) { "Vulkan initialization failed" }
    }

    fun run(input: FloatArray): Array<FloatArray> {
        val out = checkNotNull(predict(handle,input))
        return Array(56) { out.copyOfRange(it * 8400, (it + 1) * 8400) }
    }

    fun close() = destroy(handle)
}

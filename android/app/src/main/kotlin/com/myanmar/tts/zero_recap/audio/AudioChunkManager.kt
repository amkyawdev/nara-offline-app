package com.myanmar.tts.zero_recap.audio

/** Fixed-size audio windows shared by the ASR and memory controllers. */
class AudioChunkManager(
    val sampleRate: Int = 16_000,
    var chunkSeconds: Int = 20,
) {
    val chunkSamples: Int get() = sampleRate * chunkSeconds

    fun chunkCount(totalSamples: Long): Long =
        if (chunkSamples <= 0) 0 else (totalSamples + chunkSamples - 1) / chunkSamples

    fun chunkStartMs(index: Int): Long = index.toLong() * chunkSeconds * 1000L
}

package com.myanmar.tts.zero_recap.memory

/** Chooses an ASR window that fits the phone's heap. */
class MemoryController {

    val chunkSeconds: Int
        get() {
            val maxMb = Runtime.getRuntime().maxMemory() / (1024L * 1024L)
            return when {
                maxMb <= 192 -> 12
                maxMb <= 384 -> 16
                else -> 20
            }
        }
}

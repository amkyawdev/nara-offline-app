package com.myanmar.tts.zero_recap.memory

import android.os.Handler
import android.os.Looper
import com.myanmar.tts.zero_recap.asr.AsrEngine

/**
 * Unloads the 78 MB ASR graph after a short idle period so the phone keeps its
 * memory for playback and the renderer.
 */
class ModelLifecycleManager(
    private val engine: AsrEngine,
    private val idleMs: Long = 90_000,
) {
    private val handler = Handler(Looper.getMainLooper())
    private val unload = Runnable { engine.close() }

    fun touch() {
        handler.removeCallbacks(unload)
        handler.postDelayed(unload, idleMs)
    }

    fun cancel() {
        handler.removeCallbacks(unload)
    }

    fun close() {
        handler.removeCallbacks(unload)
        engine.close()
    }
}

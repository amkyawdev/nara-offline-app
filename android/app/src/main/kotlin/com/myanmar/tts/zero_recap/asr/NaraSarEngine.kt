package com.myanmar.tts.zero_recap.asr

import android.content.Context
import com.myanmar.tts.core.BurmeseAsr

/** Nara ASR: offline Burmese speech-to-text on ONNX Runtime. */
class NaraSarEngine(context: Context) : AsrEngine {

    private val asr = BurmeseAsr(context)

    var chunkSeconds: Int = 20
        set(value) {
            field = value
            asr.chunkSeconds = value
        }

    override fun transcribe(
        videoUri: String,
        modelDir: String,
        onProgress: (Int, String) -> Unit,
    ): List<Map<String, Any?>> = asr.transcribe(videoUri, modelDir, onProgress)

    override fun close() = asr.close()
}

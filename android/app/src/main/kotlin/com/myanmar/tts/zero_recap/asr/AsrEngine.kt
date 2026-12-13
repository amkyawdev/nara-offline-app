package com.myanmar.tts.zero_recap.asr

/** One speech-to-text backend used by the sequential movie worker. */
interface AsrEngine {
    fun transcribe(
        videoUri: String,
        modelDir: String,
        onProgress: (Int, String) -> Unit,
    ): List<Map<String, Any?>>

    fun close()
}

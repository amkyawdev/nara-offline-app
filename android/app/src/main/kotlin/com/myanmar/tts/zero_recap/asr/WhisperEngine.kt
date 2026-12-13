package com.myanmar.tts.zero_recap.asr

/**
 * Reserved for an on-device Whisper model. The current cloud Whisper path runs
 * through the Nara Worker (Workers AI), so this engine is not wired in yet.
 */
class WhisperEngine : AsrEngine {

    override fun transcribe(
        videoUri: String,
        modelDir: String,
        onProgress: (Int, String) -> Unit,
    ): List<Map<String, Any?>> =
        throw UnsupportedOperationException("Whisper runs through the Nara Worker")

    override fun close() {}
}

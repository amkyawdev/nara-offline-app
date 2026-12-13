package com.myanmar.tts.zero_recap.translation

import java.io.File

/**
 * Prefers the offline NMT engine when a model is installed. Returning null
 * tells the caller to use the existing cloud translation path.
 */
class TranslationManager(modelDir: File) {

    private val nmt = MyanmarNmtEngine(modelDir)

    fun translateOffline(texts: List<String>): List<String>? = runCatching {
        if (nmt.available) nmt.translate(texts) else null
    }.getOrNull()

    fun close() = nmt.close()
}

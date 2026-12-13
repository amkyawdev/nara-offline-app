package com.myanmar.tts.zero_recap.translation

/** Offline or remote text translation backend. */
interface TranslationEngine {
    val available: Boolean

    fun translate(texts: List<String>): List<String>

    fun close()
}

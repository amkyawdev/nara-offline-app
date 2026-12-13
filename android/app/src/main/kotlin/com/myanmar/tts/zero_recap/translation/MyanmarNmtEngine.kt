package com.myanmar.tts.zero_recap.translation

import java.io.File

/**
 * Placeholder for an on-device English→Myanmar NMT graph.
 *
 * The model is intentionally not bundled: a usable NMT graph plus tokenizer is
 * 100–600 MB and needs its own license. Drop the exported graph/tokenizer into
 * this folder and implement [translate] with the chosen runtime.
 */
class MyanmarNmtEngine(private val modelDir: File) : TranslationEngine {

    override val available: Boolean =
        File(modelDir, "encoder_model.onnx").isFile &&
            File(modelDir, "decoder_model.onnx").isFile

    override fun translate(texts: List<String>): List<String> {
        if (!available) {
            throw IllegalStateException("Myanmar NMT model is not installed")
        }
        throw UnsupportedOperationException("Myanmar NMT runtime is not wired yet")
    }

    override fun close() {}
}

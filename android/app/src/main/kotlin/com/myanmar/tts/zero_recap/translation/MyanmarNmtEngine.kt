package com.myanmar.tts.zero_recap.translation

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import java.io.File
import java.nio.LongBuffer

/**
 * Offline English → Myanmar NMT (freococo MyanmarTranslator-210M-Pro, INT8 ONNX).
 * Greedy decoding without a KV cache keeps the runtime small; each subtitle line
 * is short, so this is acceptable on a phone.
 */
class MyanmarNmtEngine(private val modelDir: File) : TranslationEngine {

    companion object {
        const val BOS = 1L
        const val EOS = 2L
        const val TO_MYANMAR = 65536L
        const val MAX_TOKENS = 160
    }

    private val env: OrtEnvironment = OrtEnvironment.getEnvironment()
    @Volatile private var encoder: OrtSession? = null
    @Volatile private var decoder: OrtSession? = null
    @Volatile private var tokenizer: SentencePieceTokenizer? = null

    override val available: Boolean =
        File(modelDir, "encoder_int8.onnx").isFile &&
            File(modelDir, "decoder_int8.onnx").isFile &&
            File(modelDir, "tokenizer.model").isFile

    override fun translate(texts: List<String>): List<String> {
        if (!available) throw IllegalStateException("Myanmar NMT model is not installed")
        ensureLoaded()
        return texts.map { translateOne(it) }
    }

    override fun close() {
        runCatching { encoder?.close() }
        runCatching { decoder?.close() }
        encoder = null
        decoder = null
        tokenizer = null
    }

    private fun ensureLoaded() {
        if (encoder != null && decoder != null && tokenizer != null) return
        val options = OrtSession.SessionOptions().apply {
            setOptimizationLevel(OrtSession.SessionOptions.OptLevel.BASIC_OPT)
            setIntraOpNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(1, 2))
            setInterOpNumThreads(1)
        }
        encoder = env.createSession(File(modelDir, "encoder_int8.onnx").absolutePath, options)
        decoder = env.createSession(File(modelDir, "decoder_int8.onnx").absolutePath, options)
        tokenizer = SentencePieceTokenizer(File(modelDir, "tokenizer.model"))
    }

    private fun translateOne(text: String): String {
        val sp = tokenizer ?: return text
        val enc = encoder ?: return text
        val dec = decoder ?: return text
        val source = ArrayList<Long>()
        source.add(TO_MYANMAR)
        for (id in sp.encode(text).take(1020)) source.add(id.toLong())
        source.add(EOS)
        val input = OnnxTensor.createTensor(
            env,
            LongBuffer.wrap(source.toLongArray()),
            longArrayOf(1, source.size.toLong()),
        )
        val encoded = try {
            enc.run(mapOf("input_ids" to input))
        } finally {
            runCatching { input.close() }
        }
        try {
            val encOut = encoded.get("enc_out").get() as OnnxTensor
            val encMask = encoded.get("enc_mask").get() as OnnxTensor
            val tokens = ArrayList<Long>()
            tokens.add(BOS)
            var next = BOS
            var step = 0
            while (next != EOS && step < MAX_TOKENS) {
                step++
                val ids = OnnxTensor.createTensor(
                    env,
                    LongBuffer.wrap(tokens.toLongArray()),
                    longArrayOf(1, tokens.size.toLong()),
                )
                val stepResult = dec.run(
                    mapOf("tgt_in" to ids, "enc_out" to encOut, "enc_mask" to encMask),
                )
                runCatching { ids.close() }
                val logits = stepResult.get("logits").get() as OnnxTensor
                next = argmaxLast(logits)
                runCatching { stepResult.close() }
                if (next != EOS) tokens.add(next)
            }
            return sp.decode(tokens.drop(1).map { it.toInt() })
        } finally {
            runCatching { encoded.close() }
        }
    }

    private fun argmaxLast(logits: OnnxTensor): Long {
        val shape = logits.info.shape
        val seq = shape[1].toInt()
        val vocab = shape[2].toInt()
        val buffer = logits.floatBuffer
        val base = (seq - 1) * vocab
        var best = 0
        var bestValue = -Float.MAX_VALUE
        for (index in 0 until vocab) {
            val value = buffer.get(base + index)
            if (value > bestValue) {
                bestValue = value
                best = index
            }
        }
        return best.toLong()
    }
}

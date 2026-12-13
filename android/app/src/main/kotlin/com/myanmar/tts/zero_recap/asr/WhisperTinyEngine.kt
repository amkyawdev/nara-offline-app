package com.myanmar.tts.zero_recap.asr

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import com.myanmar.tts.zero_recap.audio.FFmpegExtractor
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.LongBuffer
import kotlin.math.min

/**
 * On-device multilingual Whisper Tiny (Xenova ONNX export).
 *
 * Audio is decoded to a temp WAV, read in 30-second windows, turned into
 * Whisper's 80-bin log-mel features and decoded greedily with the encoder +
 * decoder-with-past graphs. Burmese should still use freococo; Whisper Tiny is
 * for the movie's original language.
 */
class WhisperTinyEngine(private val context: Context) : AsrEngine {

    private val env: OrtEnvironment = OrtEnvironment.getEnvironment()
    @Volatile private var encoder: OrtSession? = null
    @Volatile private var decoder: OrtSession? = null
    @Volatile private var decoderPast: OrtSession? = null
    @Volatile private var tokenizer: WhisperTokenizer? = null
    @Volatile private var mel: WhisperMel? = null
    @Volatile private var loadedDir: String? = null

    override fun transcribe(
        videoUri: String,
        modelDir: String,
        onProgress: (Int, String) -> Unit,
    ): List<Map<String, Any?>> {
        ensureLoaded(modelDir)
        val temp = File(context.cacheDir, "whisper-${System.currentTimeMillis()}.wav")
        var reader: WavChunkReader? = null
        try {
            onProgress(0, "Extracting audio")
            FFmpegExtractor(context).extractToWav(videoUri, temp.absolutePath)
            reader = WavChunkReader(temp)
            val cues = mutableListOf<Map<String, Any?>>()
            val total = reader.totalSamples
            var offset = 0L
            var chunk = 0
            var language: Int? = null
            while (offset < total) {
                val count = min(WhisperMel.CHUNK_SAMPLES.toLong(), total - offset).toInt()
                val samples = reader.read(offset, count)
                val result = transcribeChunk(samples, language)
                language = result.language
                val chunkStartMs = offset * 1000L / WhisperMel.SAMPLE_RATE
                val chunkEndMs = (offset + count) * 1000L / WhisperMel.SAMPLE_RATE
                if (result.segments.isNotEmpty()) {
                    for (segment in result.segments) {
                        val startMs = chunkStartMs + (segment.startSec * 1000).toLong()
                        val endMs = chunkStartMs + (segment.endSec * 1000).toLong()
                        cues.add(
                            mapOf(
                                "startMs" to startMs.coerceAtMost(chunkEndMs),
                                "endMs" to endMs.coerceAtLeast(startMs + 300)
                                    .coerceAtMost(chunkEndMs),
                                "text" to segment.text,
                            ),
                        )
                    }
                } else if (result.text.isNotBlank()) {
                    cues.addAll(splitCues(result.text, chunkStartMs, chunkEndMs))
                }
                offset += count
                chunk++
                val percent = 30 + (offset * 60 / total).toInt()
                onProgress(percent.coerceIn(30, 92), "Transcribing $chunk")
            }
            onProgress(95, "Building subtitles")
            return cues
        } finally {
            reader?.close()
            temp.delete()
        }
    }

    override fun close() {
        runCatching { encoder?.close() }
        runCatching { decoder?.close() }
        runCatching { decoderPast?.close() }
        encoder = null
        decoder = null
        decoderPast = null
        tokenizer = null
        mel = null
        loadedDir = null
    }

    private fun ensureLoaded(modelDir: String) {
        if (loadedDir == modelDir && encoder != null && decoder != null && decoderPast != null) {
            return
        }
        close()
        val options = OrtSession.SessionOptions().apply {
            setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
            setIntraOpNumThreads(Runtime.getRuntime().availableProcessors().coerceIn(1, 2))
            setInterOpNumThreads(1)
        }
        encoder = env.createSession(File(modelDir, "encoder_model_quantized.onnx").absolutePath, options)
        decoder = env.createSession(File(modelDir, "decoder_model_quantized.onnx").absolutePath, options)
        decoderPast = env.createSession(
            File(modelDir, "decoder_with_past_model_quantized.onnx").absolutePath,
            options,
        )
        tokenizer = WhisperTokenizer(File(modelDir, "tokenizer.json"))
        mel = WhisperMel(File(modelDir, "mel80.bin"))
        loadedDir = modelDir
    }

    private fun transcribeChunk(
        samples: FloatArray,
        language: Int?,
    ): WhisperChunkResult {
        val features = mel?.features(samples) ?: throw IllegalStateException("Whisper mel not loaded")
        val hidden = runEncoder(features)
        try {
            val lang = language ?: detectLanguage(hidden)
            val ids = decodeLoop(hidden, lang)
            val text = tokenizer?.decode(ids) ?: ""
            val chunkSeconds = samples.size.toDouble() / WhisperMel.SAMPLE_RATE
            return WhisperChunkResult(
                text = text,
                language = lang,
                segments = segmentsFromTokens(ids, chunkSeconds),
            )
        } finally {
            runCatching { hidden.close() }
        }
    }

    private fun segmentsFromTokens(ids: List<Int>, chunkSeconds: Double): List<WhisperSegment> {
        val tokenizer = tokenizer ?: return emptyList()
        val segments = mutableListOf<WhisperSegment>()
        var start: Double? = null
        val textTokens = mutableListOf<Int>()
        for (id in ids) {
            if (id >= 50364) {
                val time = (id - 50364) * 0.02
                if (start == null) {
                    start = time
                } else if (textTokens.isNotEmpty()) {
                    val text = tokenizer.decode(textTokens)
                    if (text.isNotBlank()) {
                        segments.add(WhisperSegment(start, time.coerceAtLeast(start + 0.2), text))
                    }
                    textTokens.clear()
                    start = time
                } else {
                    start = time
                }
            } else {
                textTokens.add(id)
            }
        }
        val begin = start
        if (begin != null && textTokens.isNotEmpty()) {
            val text = tokenizer.decode(textTokens)
            if (text.isNotBlank()) {
                segments.add(WhisperSegment(begin, maxOf(chunkSeconds, begin + 0.3), text))
            }
        }
        return segments
    }

    private fun runEncoder(features: FloatArray): OnnxTensor {
        val tensor = OnnxTensor.createTensor(
            env,
            FloatBuffer.wrap(features),
            longArrayOf(1, WhisperMel.N_MELS.toLong(), WhisperMel.FRAMES.toLong()),
        )
        val session = encoder ?: throw IllegalStateException("Whisper encoder not loaded")
        return try {
            session.run(mapOf("input_features" to tensor)).use { result ->
                val output = result.get("last_hidden_state").get() as OnnxTensor
                val shape = output.info.shape
                val count = shape.fold(1L) { acc, value -> acc * value }.toInt()
                val copy = FloatArray(count)
                output.floatBuffer.get(copy)
                OnnxTensor.createTensor(env, FloatBuffer.wrap(copy), shape)
            }
        } finally {
            runCatching { tensor.close() }
        }
    }

    private fun detectLanguage(hidden: OnnxTensor): Int {
        val session = decoder ?: throw IllegalStateException("Whisper decoder not loaded")
        val ids = OnnxTensor.createTensor(
            env,
            LongBuffer.wrap(longArrayOf(WhisperTokenizer.START.toLong())),
            longArrayOf(1, 1),
        )
        return try {
            session.run(mapOf("input_ids" to ids, "encoder_hidden_states" to hidden)).use { result ->
                val logits = result.get("logits").get() as OnnxTensor
                argmax(
                    logits,
                    WhisperTokenizer.FIRST_LANGUAGE,
                    WhisperTokenizer.LAST_LANGUAGE,
                )
            }
        } finally {
            runCatching { ids.close() }
        }
    }

    private fun decodeLoop(hidden: OnnxTensor, language: Int): List<Int> {
        val first = decoder ?: throw IllegalStateException("Whisper decoder not loaded")
        val past = decoderPast ?: throw IllegalStateException("Whisper past decoder not loaded")
        val prompt = longArrayOf(
            WhisperTokenizer.START.toLong(),
            language.toLong(),
            WhisperTokenizer.TRANSCRIBE.toLong(),
        )
        val ids = OnnxTensor.createTensor(
            env,
            LongBuffer.wrap(prompt),
            longArrayOf(1, prompt.size.toLong()),
        )
        val encoderCache = HashMap<String, OnnxTensor>()
        val decoderCache = HashMap<String, OnnxTensor>()
        val output = mutableListOf<Int>()
        val results = mutableListOf<OrtSession.Result>()
        try {
            val firstResult = first.run(
                mapOf("input_ids" to ids, "encoder_hidden_states" to hidden),
            )
            results.add(firstResult)
            var logits = firstResult.get("logits").get() as OnnxTensor
            var next = argmax(logits, 0, logits.info.shape[2].toInt())
            collectCaches(firstResult, encoderCache, decoderCache, decoderOnly = false)
            output.add(next)
            var step = 0
            while (next != WhisperTokenizer.END && step < 120) {
                step++
                val token = OnnxTensor.createTensor(
                    env,
                    LongBuffer.wrap(longArrayOf(next.toLong())),
                    longArrayOf(1, 1),
                )
                val feeds = HashMap<String, OnnxTensor>()
                feeds["input_ids"] = token
                for ((name, tensor) in encoderCache) {
                    feeds[name.replace("present.", "past_key_values.")] = tensor
                }
                for ((name, tensor) in decoderCache) {
                    feeds[name.replace("present.", "past_key_values.")] = tensor
                }
                val stepResult = past.run(feeds)
                results.add(stepResult)
                runCatching { token.close() }
                logits = stepResult.get("logits").get() as OnnxTensor
                next = argmax(logits, 0, logits.info.shape[2].toInt())
                decoderCache.clear()
                collectCaches(stepResult, encoderCache, decoderCache, decoderOnly = true)
                if (next != WhisperTokenizer.END) output.add(next)
            }
            return output
        } finally {
            runCatching { ids.close() }
            results.forEach { runCatching { it.close() } }
        }
    }

    private fun collectCaches(
        result: OrtSession.Result,
        encoderCache: MutableMap<String, OnnxTensor>,
        decoderCache: MutableMap<String, OnnxTensor>,
        decoderOnly: Boolean,
    ) {
        for (entry in result) {
            val name = entry.key
            if (!name.startsWith("present.")) continue
            val tensor = entry.value as? OnnxTensor ?: continue
            if (name.contains(".encoder.")) {
                if (!decoderOnly) encoderCache[name] = tensor
            } else if (name.contains(".decoder.")) {
                decoderCache[name] = tensor
            }
        }
    }

    private fun argmax(logits: OnnxTensor, from: Int, to: Int): Int {
        val shape = logits.info.shape
        val seq = shape[1].toInt()
        val vocab = shape[2].toInt()
        val buffer = logits.floatBuffer
        val base = (seq - 1) * vocab
        var best = from
        var bestValue = -Float.MAX_VALUE
        for (index in from until to.coerceAtMost(vocab)) {
            val value = buffer.get(base + index)
            if (value > bestValue) {
                bestValue = value
                best = index
            }
        }
        return best
    }

    private fun splitCues(text: String, startMs: Long, endMs: Long): List<Map<String, Any?>> {
        val parts = text.split(Regex("(?<=[.!?။၊])\\s+"))
            .map { it.trim() }
            .filter { it.isNotEmpty() }
        if (parts.isEmpty()) return emptyList()
        if (parts.size == 1) {
            return listOf(mapOf("startMs" to startMs, "endMs" to endMs, "text" to parts.first()))
        }
        val total = parts.sumOf { it.length }.coerceAtLeast(1)
        var cursor = startMs
        val out = mutableListOf<Map<String, Any?>>()
        for ((index, part) in parts.withIndex()) {
            val span = if (index == parts.lastIndex) {
                endMs - cursor
            } else {
                ((endMs - startMs) * part.length / total).coerceAtLeast(300L)
            }
            val end = if (index == parts.lastIndex) endMs else (cursor + span).coerceAtMost(endMs)
            out.add(mapOf("startMs" to cursor, "endMs" to end, "text" to part))
            cursor = end
        }
        return out
    }

    private data class WhisperSegment(
        val startSec: Double,
        val endSec: Double,
        val text: String,
    )

    private data class WhisperChunkResult(
        val text: String,
        val language: Int,
        val segments: List<WhisperSegment>,
    )

    /** Reads 16-bit PCM WAV windows without loading the whole movie. */
    private class WavChunkReader(file: File) {
        private val raf = RandomAccessFile(file, "r")
        private val sampleRate: Int
        private val channels: Int
        private val dataStart: Long
        private val dataBytes: Long
        val totalSamples: Long

        init {
            val header = ByteArray(12)
            raf.readFully(header)
            require(String(header, 0, 4, Charsets.US_ASCII) == "RIFF")
            var rate = 16_000
            var ch = 1
            var start = -1L
            var bytes = 0L
            while (raf.filePointer + 8 <= raf.length()) {
                val id = ByteArray(4)
                raf.readFully(id)
                val size = readIntLe()
                val name = String(id, Charsets.US_ASCII)
                if (name == "fmt ") {
                    val fmt = ByteArray(size)
                    raf.readFully(fmt)
                    val buffer = ByteBuffer.wrap(fmt).order(ByteOrder.LITTLE_ENDIAN)
                    buffer.short
                    ch = buffer.short.toInt()
                    rate = buffer.int
                } else if (name == "data") {
                    start = raf.filePointer
                    bytes = min(size.toLong(), raf.length() - start)
                    break
                } else {
                    raf.seek(raf.filePointer + size + (size and 1))
                }
            }
            require(start > 0 && ch > 0) { "invalid WAV file" }
            sampleRate = rate
            channels = ch
            dataStart = start
            dataBytes = bytes
            totalSamples = bytes / (2L * ch)
        }

        fun read(startSample: Long, count: Int): FloatArray {
            val frames = count.coerceAtLeast(0)
            val out = FloatArray(frames)
            if (frames == 0) return out
            val byteCount = frames * channels * 2
            val bytes = ByteArray(byteCount)
            raf.seek(dataStart + startSample * channels * 2)
            val available = min(byteCount.toLong(), dataBytes - startSample * channels * 2)
            if (available <= 0) return out
            raf.readFully(bytes, 0, available.toInt())
            val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
            for (frame in 0 until frames) {
                var sum = 0f
                for (channel in 0 until channels) {
                    sum += buffer.short / 32768f
                }
                out[frame] = sum / channels
            }
            return out
        }

        fun close() = raf.close()

        private fun readIntLe(): Int {
            val bytes = ByteArray(4)
            raf.readFully(bytes)
            return ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).int
        }
    }
}

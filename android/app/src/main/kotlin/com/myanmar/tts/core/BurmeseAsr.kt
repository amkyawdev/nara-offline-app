package com.myanmar.tts.core

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import org.json.JSONObject
import java.io.File
import java.nio.ByteOrder
import java.nio.FloatBuffer
import kotlin.math.min

/**
 * On-device Burmese ASR with the freococo Myanmar ONNX model.
 *
 * The graph takes 16 kHz mono float samples and returns one CTC id per frame;
 * the log-mel front end is part of the graph. Audio is decoded from the video
 * with MediaCodec, downmixed, resampled and transcribed in 20-second chunks.
 */
class BurmeseAsr(private val context: Context) {

    private val ortEnv: OrtEnvironment = OrtEnvironment.getEnvironment()
    var chunkSeconds = 20
    @Volatile private var session: OrtSession? = null
    @Volatile private var sessionDir: String? = null

    /** Keep the 78 MB graph loaded between runs instead of reloading it. */
    private fun sessionFor(modelDir: String): OrtSession {
        session?.let { if (sessionDir == modelDir) return it }
        synchronized(this) {
            session?.let { if (sessionDir == modelDir) return it }
            val options = OrtSession.SessionOptions().apply {
                setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
                setIntraOpNumThreads(
                    Runtime.getRuntime().availableProcessors().coerceIn(1, 2),
                )
                setInterOpNumThreads(1)
                setMemoryPatternOptimization(true)
            }
            val modelPath = File(modelDir, "freococo.onnx").absolutePath
            val created = try {
                ortEnv.createSession(modelPath, options)
            } catch (error: Throwable) {
                // Some low-memory phones reject the optimized arena; retry lean.
                val basic = OrtSession.SessionOptions().apply {
                    setOptimizationLevel(OrtSession.SessionOptions.OptLevel.BASIC_OPT)
                    setIntraOpNumThreads(1)
                    setInterOpNumThreads(1)
                    setMemoryPatternOptimization(false)
                }
                ortEnv.createSession(modelPath, basic)
            }
            runCatching { session?.close() }
            session = created
            sessionDir = modelDir
            return created
        }
    }

    fun close() {
        synchronized(this) {
            runCatching { session?.close() }
            session = null
            sessionDir = null
        }
    }

    /** Decode the video's audio track to a 16 kHz mono PCM WAV file. */
    fun extractAudio(videoUri: String, outputPath: String): String {
        // 8 minutes of 16 kHz mono 16-bit audio is ~15.4 MB, the cloud cap.
        val samples = decodeAudio(videoUri, { _, _ -> }, maxSamples = 16_000 * 480)
        val pcm = com.myanmar.tts.audio.AudioConverter.floatToPcm16(samples)
        val file = File(outputPath)
        file.parentFile?.mkdirs()
        java.io.DataOutputStream(
            java.io.BufferedOutputStream(java.io.FileOutputStream(file))
        ).use { out ->
            fun le16(value: Int) {
                out.write(value and 0xFF)
                out.write((value ushr 8) and 0xFF)
            }
            fun le32(value: Int) {
                out.write(value and 0xFF)
                out.write((value ushr 8) and 0xFF)
                out.write((value ushr 16) and 0xFF)
                out.write((value ushr 24) and 0xFF)
            }
            val dataSize = pcm.size * 2
            out.write("RIFF".toByteArray())
            le32(36 + dataSize)
            out.write("WAVE".toByteArray())
            out.write("fmt ".toByteArray())
            le32(16)
            le16(1)
            le16(1)
            le32(16000)
            le32(16000 * 2)
            le16(2)
            le16(16)
            out.write("data".toByteArray())
            le32(dataSize)
            for (value in pcm) le16(value.toInt())
        }
        return file.absolutePath
    }

    fun transcribe(
        videoUri: String,
        modelDir: String,
        onProgress: (Int, String) -> Unit,
    ): List<Map<String, Any?>> {
        onProgress(0, "Loading ASR model")
        val vocab = loadVocab(File(modelDir, "vocab.json"))
        val session = sessionFor(modelDir)
        val cues = mutableListOf<Map<String, Any?>>()
        val chunkSize = 16_000 * chunkSeconds
        var chunk = FloatArray(chunkSize)
        var filled = 0
        var chunkStartSample = 0L
        var totalSamples = 0L

        fun flushChunk() {
            if (filled == 0) return
            val part = if (filled == chunk.size) chunk else chunk.copyOf(filled)
            val chunkStartMs = chunkStartSample * 1000L / 16_000
            val pitch = PitchAnalyzer.analyze(part)
            val ids = runModel(ortEnv, session, part)
            if (ids.isNotEmpty()) {
                val frameSec = (part.size / 16_000.0) / ids.size
                for (cue in decodeCues(ids, vocab, frameSec, chunkStartMs)) {
                    val startMs = (cue["startMs"] as? Number)?.toLong() ?: chunkStartMs
                    val endMs = (cue["endMs"] as? Number)?.toLong() ?: startMs
                    val relStart = (startMs - chunkStartMs).coerceAtLeast(0)
                    val relEnd = (endMs - chunkStartMs).coerceAtLeast(relStart + 1)
                    val values = pitch
                        .filter { it.first in relStart..relEnd }
                        .map { it.second }
                        .sorted()
                    val median = if (values.isEmpty()) null else values[values.size / 2]
                    val gender = when {
                        median == null -> "unknown"
                        median < 165f -> "male"
                        else -> "female"
                    }
                    cues.add(cue + mapOf("gender" to gender))
                }
            }
            chunkStartSample += filled
            chunk = FloatArray(chunkSize)
            filled = 0
        }

        decodeAudioStreaming(
            videoUri,
            onProgress = { percent, stage ->
                onProgress((percent * 0.25).toInt().coerceIn(0, 25), stage)
            },
        ) { buffer, sampleRate, positionUs, durationUs ->
            val mono = if (sampleRate == 16_000) {
                buffer
            } else {
                Resampler.resample(buffer, sampleRate, 16_000)
            }
            var offset = 0
            while (offset < mono.size) {
                val take = min(mono.size - offset, chunk.size - filled)
                System.arraycopy(mono, offset, chunk, filled, take)
                offset += take
                filled += take
                totalSamples += take
                if (filled == chunk.size) {
                    flushChunk()
                    val percent = if (durationUs > 0) {
                        30 + (positionUs * 60 / durationUs).toInt()
                    } else {
                        30
                    }
                    onProgress(percent.coerceIn(30, 90), "Transcribing")
                }
            }
        }
        flushChunk()
        if (totalSamples < 8000) return emptyList()
        onProgress(95, "Building subtitles")
        return cues
    }

    private fun runModel(
        env: OrtEnvironment,
        session: OrtSession,
        samples: FloatArray,
    ): LongArray {
        val tensor = OnnxTensor.createTensor(
            env,
            FloatBuffer.wrap(samples),
            longArrayOf(1, samples.size.toLong()),
        )
        return try {
            session.run(mapOf("audio" to tensor)).use { result ->
                var output: OnnxTensor? = null
                for (entry in result) {
                    if (entry.value is OnnxTensor) {
                        output = entry.value as OnnxTensor
                        break
                    }
                }
                val tensorOut = output ?: return LongArray(0)
                val buffer = tensorOut.longBuffer
                val ids = LongArray(buffer.remaining())
                buffer.get(ids)
                ids
            }
        } finally {
            runCatching { tensor.close() }
        }
    }

    private fun decodeCues(
        ids: LongArray,
        vocab: Array<String?>,
        frameSec: Double,
        offsetMs: Long,
    ): List<Map<String, Any?>> {
        data class Token(val text: String, val frame: Int)

        val tokens = mutableListOf<Token>()
        var previous = -1L
        for (index in ids.indices) {
            val id = ids[index]
            if (id != 0L && id != previous) {
                val text = vocab.getOrNull(id.toInt())?.trim()
                // ids 0/1 are <blank>/<unk>; any other <...> token is metadata.
                if (!text.isNullOrEmpty() && !text.startsWith("<")) {
                    tokens.add(Token(text, index))
                }
            }
            previous = id
        }
        if (tokens.isEmpty()) return emptyList()

        val cues = mutableListOf<Map<String, Any?>>()
        var startFrame = -1
        var endFrame = -1
        val text = StringBuilder()

        fun flush() {
            if (startFrame >= 0 && text.isNotBlank()) {
                val startMs = offsetMs + (startFrame * frameSec * 1000).toLong()
                val endMs = offsetMs +
                    ((endFrame + 1) * frameSec * 1000).toLong().coerceAtLeast(
                        (startFrame * frameSec * 1000).toLong() + 300,
                    )
                cues.add(
                    mapOf(
                        "startMs" to startMs,
                        "endMs" to endMs,
                        "text" to text.toString().trim(),
                    ),
                )
            }
            startFrame = -1
            endFrame = -1
            text.setLength(0)
        }

        for (token in tokens) {
            if (startFrame < 0) {
                startFrame = token.frame
                text.append(token.text)
            } else {
                val gap = (token.frame - endFrame) * frameSec
                val span = (token.frame - startFrame) * frameSec
                val sentenceEnd =
                    token.text.contains("။") || token.text.contains("၊")
                if (gap > 0.7 || span > 5.0 || sentenceEnd) {
                    flush()
                    startFrame = token.frame
                    text.append(token.text)
                } else {
                    // Burmese syllables join without spaces; the vocab has no
                    // space token, so inserting one would corrupt the text.
                    text.append(token.text)
                }
            }
            endFrame = token.frame
        }
        flush()
        return cues
    }

    private fun loadVocab(file: File): Array<String?> {
        val json = JSONObject(file.readText())
        var maxId = 0
        val keys = json.keys()
        while (keys.hasNext()) {
            val id = json.optInt(keys.next(), -1)
            if (id > maxId) maxId = id
        }
        val vocab = arrayOfNulls<String>(maxId + 1)
        val names = json.keys()
        while (names.hasNext()) {
            val key = names.next()
            val id = json.optInt(key, -1)
            if (id in vocab.indices) vocab[id] = key
        }
        return vocab
    }

    private fun decodeAudio(
        videoUri: String,
        onProgress: (Int, String) -> Unit,
        maxSamples: Int = 0,
    ): FloatArray {
        val chunks = mutableListOf<FloatArray>()
        var total = 0
        decodeAudioStreaming(videoUri, onProgress) { buffer, sampleRate, _, _ ->
            val mono = if (sampleRate == 16_000) {
                buffer
            } else {
                Resampler.resample(buffer, sampleRate, 16_000)
            }
            total += mono.size
            if (maxSamples > 0 && total > maxSamples) {
                throw IllegalStateException(
                    "Cloud ASR အတွက် အသံဖိုင် ၈ မိနစ်ခန့်သာ ထောက်ပံ့ပါသည်။ " +
                        "ဗီဒီယို အတိုလုပ်ပါ သို့မဟုတ် On-device ASR ကို ရွေးပါ။",
                )
            }
            if (mono.isNotEmpty()) chunks.add(mono)
        }
        val merged = FloatArray(total)
        var at = 0
        for (chunk in chunks) {
            System.arraycopy(chunk, 0, merged, at, chunk.size)
            at += chunk.size
        }
        return normalizeLoudness(merged)
    }

    /**
     * Decode the audio track and hand each downmixed buffer to [onSamples]
     * without keeping the whole clip in memory.
     */
    private fun decodeAudioStreaming(
        videoUri: String,
        onProgress: (Int, String) -> Unit,
        onSamples: (FloatArray, Int, Long, Long) -> Unit,
    ) {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            if (videoUri.startsWith("content://")) {
                extractor.setDataSource(context, Uri.parse(videoUri), null)
            } else {
                extractor.setDataSource(videoUri.removePrefix("file://"))
            }
            var trackIndex = -1
            var format: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val candidate = extractor.getTrackFormat(index)
                val mime = candidate.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    trackIndex = index
                    format = candidate
                    break
                }
            }
            if (trackIndex < 0 || format == null) return
            extractor.selectTrack(trackIndex)

            val mime = format.getString(MediaFormat.KEY_MIME) ?: return
            var sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            val durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) {
                format.getLong(MediaFormat.KEY_DURATION)
            } else {
                0L
            }
            val decoder = MediaCodec.createDecoderByType(mime)
            codec = decoder
            decoder.configure(format, null, null, 0)
            decoder.start()

            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false
            while (!outputDone) {
                if (!inputDone) {
                    val inputIndex = decoder.dequeueInputBuffer(10_000)
                    if (inputIndex >= 0) {
                        val input = decoder.getInputBuffer(inputIndex)
                        if (input != null) {
                            input.clear()
                            val size = extractor.readSampleData(input, 0)
                            if (size < 0) {
                                decoder.queueInputBuffer(
                                    inputIndex,
                                    0,
                                    0,
                                    0,
                                    MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                )
                                inputDone = true
                            } else {
                                decoder.queueInputBuffer(
                                    inputIndex,
                                    0,
                                    size,
                                    extractor.sampleTime,
                                    0,
                                )
                                extractor.advance()
                            }
                        }
                    }
                }
                val outputIndex = decoder.dequeueOutputBuffer(info, 10_000)
                when {
                    outputIndex >= 0 -> {
                        val output = decoder.getOutputBuffer(outputIndex)
                        if (output != null && info.size > 0) {
                            output.position(info.offset)
                            output.limit(info.offset + info.size)
                            val outFormat = decoder.outputFormat
                            if (outFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                                sampleRate = outFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            }
                            if (outFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                                channels = outFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            }
                            val encoding =
                                if (outFormat.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                                    outFormat.getInteger(MediaFormat.KEY_PCM_ENCODING)
                                } else {
                                    AudioFormat.ENCODING_PCM_16BIT
                                }
                            val floats = if (encoding == AudioFormat.ENCODING_PCM_FLOAT) {
                                val buffer = output.order(ByteOrder.nativeOrder()).asFloatBuffer()
                                FloatArray(buffer.remaining()).also { buffer.get(it) }
                            } else {
                                val buffer = output.order(ByteOrder.nativeOrder()).asShortBuffer()
                                FloatArray(buffer.remaining()) { buffer.get(it) / 32768f }
                            }
                            val mono = downmix(floats, channels)
                            if (mono.isNotEmpty()) {
                                onSamples(mono, sampleRate, info.presentationTimeUs, durationUs)
                            }
                            if (durationUs > 0) {
                                val percent = (info.presentationTimeUs * 30 / durationUs)
                                    .toInt()
                                    .coerceIn(0, 30)
                                onProgress(percent, "Decoding audio")
                            }
                        }
                        decoder.releaseOutputBuffer(outputIndex, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                            outputDone = true
                        }
                    }
                    outputIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val outFormat = decoder.outputFormat
                        sampleRate = outFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = outFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    }
                }
            }
        } finally {
            runCatching { codec?.stop() }
            runCatching { codec?.release() }
            extractor.release()
        }
    }

    /**
     * Approximate -16 dBFS RMS normalisation (the Space uses -16 LUFS).
     * Keeps ASR and cloud-upload audio at a consistent level.
     */
    private fun normalizeLoudness(samples: FloatArray): FloatArray {
        if (samples.isEmpty()) return samples
        var sum = 0.0
        for (value in samples) {
            val sample = value.toDouble()
            sum += sample * sample
        }
        val rms = kotlin.math.sqrt(sum / samples.size)
        if (rms < 1e-6) return samples
        val target = 0.15848931924611134 // 10^(-16/20)
        val gain = (target / rms).toFloat().coerceIn(0.05f, 20f)
        val output = FloatArray(samples.size)
        for (index in samples.indices) {
            output[index] = (samples[index] * gain).coerceIn(-1f, 1f)
        }
        return output
    }

    private fun downmix(samples: FloatArray, channels: Int): FloatArray {
        if (channels <= 1) return samples
        val frames = samples.size / channels
        val mono = FloatArray(frames)
        for (frame in 0 until frames) {
            var sum = 0f
            val base = frame * channels
            for (channel in 0 until channels) sum += samples[base + channel]
            mono[frame] = sum / channels
        }
        return mono
    }
}

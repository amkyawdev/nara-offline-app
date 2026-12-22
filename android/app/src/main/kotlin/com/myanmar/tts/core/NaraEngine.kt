package com.myanmar.tts.core

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OnnxValue
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.core.content.FileProvider
import com.myanmar.tts.audio.AudioConverter
import com.myanmar.tts.audio.AudioPlayer
import com.myanmar.tts.zero_recap.translation.TranslationManager
import com.myanmar.tts.zero_recap.worker.SequentialMovieWorker
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.Closeable
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.LongBuffer
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Runs the two Nara Mini v1 ONNX graphs, plays the result and writes WAV files.
 *
 * The graph contract is the one the model's own `synthesize.py` uses:
 * encoder(tokens[1,n+2], style[1,256]) -> durations, prosody, text;
 * prosody and text are repeated by [durations] along the frame axis and decoded
 * with the same style vector into 24 kHz mono audio.
 */
class NaraEngine(private val context: Context) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val env: OrtEnvironment = OrtEnvironment.getEnvironment()
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private val main: Handler = Handler(Looper.getMainLooper())

    private var eventSink: EventChannel.EventSink? = null

    @Volatile private var encoder: OrtSession? = null
    @Volatile private var decoder: OrtSession? = null
    private var styles: List<FloatArray> = emptyList()
    private var sampleRate: Int = 24000

    @Volatile private var stopRequested: Boolean = false
    @Volatile private var speaking: Boolean = false

    @Volatile private var track: AudioTrack? = null

    /** Plays finished WAV/MP3 exports (pause, seek, position). */
    private val filePlayer = AudioPlayer(context)

    private val cloneStore = CloneStore(File(context.filesDir, "clones"))
    private val cloneModelStore = CloneModelStore(File(context.filesDir, "clone_models"))
    private val asrModelStore = CloneModelStore(
        File(context.filesDir, "asr_models"),
        "thura2/freococo-myanmar-asr-onnx",
        listOf(
            CloneModelStore.FileSpec(
                "freococo.onnx",
                78_115_082L,
                "07f445eb6fd7b558e3d59accd8bdbd579f4af13ef15cd2efb8d271eca0209a3c",
            ),
            CloneModelStore.FileSpec(
                "vocab.json",
                60_989L,
                "5154e188dec1e665f0d6411f003ba91bbdf62757f45c5188f39d018e058a4e8e",
            ),
        ),
        baseUrls = listOf(
            "https://huggingface.co/thura2/freococo-myanmar-asr-onnx/resolve/main",
            "https://github.com/amkyawdev/nara-offline-app/releases/download/asr-models-v1",
        ),
    )
    private val movieWorker = SequentialMovieWorker(context)

    // Auto Scene models: shot detection, visual embeddings and voice activity.
    private val sceneTransnet = CloneModelStore(
        File(context.filesDir, "scene_models/transnet"),
        "edgetools/transnetv2",
        listOf(
            CloneModelStore.FileSpec(
                "transnetv2.onnx",
                31_250_929L,
                "c4d54a682bace32f25136ef83ca2c9d403e8f8193775efeb995172a0d95a8e0c",
            ),
        ),
        baseUrls = listOf("https://huggingface.co/edgetools/transnetv2/resolve/main"),
    )
    private val sceneMobilenet = CloneModelStore(
        File(context.filesDir, "scene_models/mobilenet"),
        "onnx-community/mobilenetv3_small_100.lamb_in1k",
        listOf(
            CloneModelStore.FileSpec(
                "model_int8.onnx",
                2_728_398L,
                "b4726af2a244cd831b1b1c2d79f667a1c162af83a8cfce90cf5f034de83e5697",
            ),
        ),
        baseUrls = listOf(
            "https://huggingface.co/onnx-community/mobilenetv3_small_100.lamb_in1k/resolve/main/onnx",
        ),
    )
    private val sceneVad = CloneModelStore(
        File(context.filesDir, "scene_models/vad"),
        "onnx-community/silero-vad",
        listOf(
            CloneModelStore.FileSpec(
                "model_int8.onnx",
                639_383L,
                "90b026c95f054d59d7bf79387b0ed93c8950f35a4d8b741cd78d4bb23a7d2776",
            ),
        ),
        baseUrls = listOf(
            "https://huggingface.co/onnx-community/silero-vad/resolve/main/onnx",
        ),
    )
    private val translateModelStore = CloneModelStore(
        File(context.filesDir, "translate_models"),
        "freococo/MyanmarTranslator-210M-Pro",
        listOf(
            CloneModelStore.FileSpec(
                "encoder_int8.onnx",
                122_293_711L,
                "a81caedf7271035e39b7fa4095bfa36a64b99475886c8cf9a39f741e3f6ad68a",
            ),
            CloneModelStore.FileSpec(
                "decoder_int8.onnx",
                192_289_110L,
                "04da58b4d95b6566ce278e6b09bb90312b56d56d80ceb06cd541755f997309a2",
            ),
            CloneModelStore.FileSpec(
                "tokenizer.model",
                2_210_735L,
                "abb0486c9edaaf32ee5b10074db0077263407d1fe4006c74ad2c6261285b6403",
            ),
            CloneModelStore.FileSpec(
                "config.json",
                857L,
                "5fd6d2b6c531397f0efb7324330dcd46630916a00344a5695ad4b589ad6b153f",
            ),
        ),
        baseUrls = listOf(
            "https://github.com/amkyawdev/nara-offline-app/releases/download/myanmar-nmt-models-v1",
        ),
    )
    @Volatile private var translationManager: TranslationManager? = null
    private val translateIdle = Runnable {
        runCatching { translationManager?.close() }
        translationManager = null
    }
    private val sceneDetector = SceneDetector(context)
    private val recapRenderer = RecapRenderer(context)
    private val streamCopyRenderer = StreamCopyRenderer(context)
    @Volatile private var toneColorEngine: ToneColorEngine? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun emit(map: Map<String, Any?>) {
        main.post { eventSink?.success(map) }
    }

    private fun emitState(state: String, message: String? = null) {
        emit(mapOf("type" to "state", "state" to state, "message" to message))
    }

    private fun isLoaded(): Boolean =
        encoder != null && decoder != null && styles.isNotEmpty()

    private fun async(result: MethodChannel.Result, block: () -> Any?) {
        executor.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (error: Throwable) {
                main.post { result.error("nara_error", error.message ?: error.toString(), null) }
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "filesDir" -> result.success(context.filesDir.absolutePath)
            "isVoiceLoaded" -> result.success(isLoaded())
            "loadVoice" -> {
                val directory = call.argument<String>("directory")
                if (directory == null) {
                    result.error("nara_error", "Missing voice directory", null)
                    return
                }
                async(result) { loadVoice(directory) }
            }
            "speak" -> {
                val chunks = readChunks(call)
                val speed = (call.argument<Double>("speed") ?: 1.0).toFloat()
                if (chunks.isEmpty()) {
                    result.error("nara_error", "No chunks to speak", null)
                    return
                }
                filePlayer.stop()
                executor.execute { speakImpl(chunks, speed) }
                result.success(null)
            }
            "stop" -> {
                stopPlayback()
                result.success(null)
            }
            "renderWav" -> {
                val chunks = readChunks(call)
                val path = call.argument<String>("path")
                val speed = (call.argument<Double>("speed") ?: 1.0).toFloat()
                if (chunks.isEmpty() || path == null) {
                    result.error("nara_error", "Missing chunks or path", null)
                    return
                }
                async(result) { renderWavImpl(chunks, path, speed) }
            }
            "renderMp3" -> {
                val chunks = readChunks(call)
                val path = call.argument<String>("path")
                val speed = (call.argument<Double>("speed") ?: 1.0).toFloat()
                val bitrate = call.argument<Int>("bitrate") ?: 128
                if (chunks.isEmpty() || path == null) {
                    result.error("nara_error", "Missing chunks or path", null)
                    return
                }
                async(result) { renderMp3Impl(chunks, path, speed, bitrate) }
            }
            "renderBoth" -> {
                val chunks = readChunks(call)
                val wavPath = call.argument<String>("wavPath")
                val mp3Path = call.argument<String>("mp3Path")
                val speed = (call.argument<Double>("speed") ?: 1.0).toFloat()
                val bitrate = call.argument<Int>("bitrate") ?: 128
                if (chunks.isEmpty() || wavPath == null || mp3Path == null) {
                    result.error("nara_error", "Missing chunks or paths", null)
                    return
                }
                async(result) { renderBothImpl(chunks, wavPath, mp3Path, speed, bitrate) }
            }
            "speakTimeline" -> {
                val cues = readTimeline(call)
                if (cues.isEmpty()) {
                    result.error("nara_error", "No timeline cues", null)
                    return
                }
                filePlayer.stop()
                executor.execute { speakTimelineImpl(cues) }
                result.success(null)
            }
            "mixWavs" -> {
                val wavA = call.argument<String>("wavA")
                val wavB = call.argument<String>("wavB")
                val wavPath = call.argument<String>("wavPath")
                val mp3Path = call.argument<String>("mp3Path")
                val bitrate = call.argument<Int>("bitrate") ?: 128
                if (wavA == null || wavB == null || wavPath == null || mp3Path == null) {
                    result.error("nara_error", "Missing mix paths", null)
                    return
                }
                async(result) { mixWavsImpl(wavA, wavB, wavPath, mp3Path, bitrate) }
            }
            "renderTimelineBoth" -> {
                val cues = readTimeline(call)
                val wavPath = call.argument<String>("wavPath")
                val mp3Path = call.argument<String>("mp3Path")
                val bitrate = call.argument<Int>("bitrate") ?: 128
                if (cues.isEmpty() || wavPath == null || mp3Path == null) {
                    result.error("nara_error", "Missing cues or paths", null)
                    return
                }
                async(result) { renderTimelineBothImpl(cues, wavPath, mp3Path, bitrate) }
            }
            "playFile" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("nara_error", "Missing path", null)
                    return
                }
                result.success(filePlayer.open(File(path)))
            }
            "pauseFile" -> result.success(filePlayer.pause())
            "resumeFile" -> result.success(filePlayer.resume())
            "seekFile" -> result.success(filePlayer.seek(call.argument<Int>("positionMs") ?: 0))
            "stopFile" -> {
                filePlayer.stop()
                result.success(null)
            }
            "playerState" -> result.success(filePlayer.state())
            "share" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("nara_error", "Missing path", null)
                    return
                }
                share(path)
                result.success(null)
            }
            "extractSubtitles" -> {
                val uri = call.argument<String>("uri")
                if (uri == null) {
                    result.error("nara_error", "Missing uri", null)
                    return
                }
                async(result) { extractSubtitles(uri) }
            }
            "videoInfo" -> {
                val uri = call.argument<String>("uri")
                if (uri == null) {
                    result.error("nara_error", "Missing uri", null)
                    return
                }
                async(result) { videoInfo(uri) }
            }
            "playVideo" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("nara_error", "Missing path", null)
                    return
                }
                try {
                    val uri = FileProvider.getUriForFile(
                        context, "${context.packageName}.fileprovider", File(path)
                    )
                    val intent = Intent(Intent.ACTION_VIEW)
                        .setDataAndType(uri, "video/mp4")
                        .addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_ACTIVITY_NEW_TASK
                        )
                    context.startActivity(intent)
                    result.success(null)
                } catch (error: Exception) {
                    result.error("no_handler", error.message, null)
                }
            }
            "saveToDownloads" -> {
                val path = call.argument<String>("path")
                val displayName = call.argument<String>("displayName")
                val mimeType = call.argument<String>("mimeType") ?: "audio/mpeg"
                if (path == null || displayName == null) {
                    result.error("nara_error", "Missing path or displayName", null)
                    return
                }
                async(result) { saveToDownloads(File(path), displayName, mimeType) }
            }
            "sha256" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("nara_error", "Missing path", null)
                    return
                }
                async(result) { sha256(File(path)) }
            }
            "deleteDirectory" -> {
                val path = call.argument<String>("path")
                async(result) {
                    File(path ?: return@async null).deleteRecursively()
                    null
                }
            }
            "cloneModelsReady" -> result.success(cloneModelStore.isReady())
            "cloneStatus" -> result.success(
                mapOf(
                    "modelsReady" to cloneModelStore.isReady(),
                    "profiles" to cloneStore.list().size,
                    "engineReady" to (toneColorEngine != null),
                ),
            )
            "downloadCloneModels" -> async(result) {
                cloneModelStore.ensure { file, done, total ->
                    emit(
                        mapOf(
                            "type" to "cloneDownload",
                            "file" to file,
                            "done" to done,
                            "total" to total,
                        ),
                    )
                }
                true
            }
            "cloneProfiles" -> result.success(
                cloneStore.list().map { profile ->
                    mapOf(
                        "id" to profile.id,
                        "name" to profile.name,
                        "createdAt" to profile.createdAt,
                        "reference" to (profile.referencePath ?: ""),
                    )
                },
            )
            "deleteClone" -> {
                val id = call.argument<String>("id")
                if (id == null) {
                    result.error("nara_error", "Missing clone id", null)
                } else {
                    cloneStore.delete(id)
                    result.success(true)
                }
            }
            "enrollClone" -> async(result) {
                val path = call.argument<String>("path")
                    ?: throw IllegalArgumentException("Missing reference path")
                val name = call.argument<String>("name")?.trim().orEmpty().ifEmpty { "My voice" }
                val (samples, rate) = WavReader.read(File(path))
                require(samples.size >= rate * 2) { "reference must be at least 2 seconds" }
                val started = System.currentTimeMillis()
                val embedding = toneColor().enroll(samples, rate)
                val profile = CloneProfile(
                    CloneStore.newId(),
                    name,
                    embedding,
                    System.currentTimeMillis().toString(),
                    path,
                )
                cloneStore.save(profile)
                mapOf(
                    "id" to profile.id,
                    "name" to profile.name,
                    "createdAt" to profile.createdAt,
                    "reference" to (profile.referencePath ?: ""),
                    "elapsedMs" to (System.currentTimeMillis() - started),
                )
            }
            "enrollTone" -> async(result) {
                val path = call.argument<String>("path")
                    ?: throw IllegalArgumentException("Missing reference path")
                val (samples, rate) = WavReader.read(File(path))
                toneColor().enroll(samples, rate).map { it.toDouble() }
            }
            "renderCloneWav" -> async(result) {
                val chunks = readChunks(call)
                val srcTone = (call.argument<List<Double>>("srcTone") ?: emptyList())
                    .map { it.toFloat() }.toFloatArray()
                val destTone = (call.argument<List<Double>>("destTone") ?: emptyList())
                    .map { it.toFloat() }.toFloatArray()
                val path = call.argument<String>("path")
                val speed = (call.argument<Double>("speed") ?: 1.0).toFloat()
                require(chunks.isNotEmpty()) { "No chunks to render" }
                require(path != null) { "Missing output path" }
                require(srcTone.size == 256 && destTone.size == 256) {
                    "Tone vectors must have 256 values"
                }
                val pcm = renderSamples(chunks, speed)
                val tone = toneColor()
                val converted = tone.convert(pcm, sampleRate, srcTone, destTone, tau = 0.7f)
                val file = File(path)
                file.parentFile?.mkdirs()
                writeWav(file, converted, tone.sampleRate)
                emitState("done")
                mapOf(
                    "path" to file.absolutePath,
                    "seconds" to converted.size.toDouble() / tone.sampleRate,
                    "bytes" to file.length(),
                    "sampleRate" to tone.sampleRate,
                )
            }
            "directoryBytes" -> {
                val path = call.argument<String>("path")
                async(result) { directoryBytes(File(path ?: return@async null)) }
            }
            "asrStatus" -> result.success(mapOf("ready" to asrModelStore.isReady()))
            "downloadAsrModels" -> async(result) {
                asrModelStore.ensure { file, done, total ->
                    emit(
                        mapOf(
                            "type" to "asrDownload",
                            "file" to file,
                            "done" to done,
                            "total" to total,
                        ),
                    )
                }
                mapOf("ready" to asrModelStore.isReady())
            }
            "sceneModelsStatus" -> result.success(
                mapOf(
                    "transnet" to sceneTransnet.isReady(),
                    "mobilenet" to sceneMobilenet.isReady(),
                    "vad" to sceneVad.isReady(),
                ),
            )
            "downloadSceneModels" -> async(result) {
                for (store in listOf(sceneTransnet, sceneMobilenet, sceneVad)) {
                    store.ensure { file, done, total ->
                        emit(
                            mapOf(
                                "type" to "sceneModelDownload",
                                "file" to file,
                                "done" to done,
                                "total" to total,
                            ),
                        )
                    }
                }
                mapOf(
                    "transnet" to sceneTransnet.isReady(),
                    "mobilenet" to sceneMobilenet.isReady(),
                    "vad" to sceneVad.isReady(),
                )
            }
            "transcribeVideo" -> {
                val uri = call.argument<String>("videoUri")
                if (uri == null) {
                    result.error("nara_error", "Missing videoUri", null)
                    return
                }
                // One on-device engine only: Nara ASR.
                async(result) {
                    movieWorker.transcribe(uri, asrModelStore.dir.absolutePath) { percent, stage ->
                        emit(
                            mapOf(
                                "type" to "asrProgress",
                                "index" to percent,
                                "message" to stage,
                            ),
                        )
                    }
                }
            }
            "translateStatus" -> result.success(
                mapOf("ready" to translateModelStore.isReady()),
            )
            "downloadTranslateModels" -> async(result) {
                translateModelStore.ensure { file, done, total ->
                    emit(
                        mapOf(
                            "type" to "translateDownload",
                            "file" to file,
                            "done" to done,
                            "total" to total,
                        ),
                    )
                }
                mapOf("ready" to translateModelStore.isReady())
            }
            "translateOffline" -> {
                val texts = call.argument<List<String>>("texts") ?: emptyList()
                async(result) {
                    main.removeCallbacks(translateIdle)
                    val manager = translationManager ?: TranslationManager(
                        translateModelStore.dir,
                    ).also { translationManager = it }
                    try {
                        manager.translateOffline(texts)
                    } finally {
                        main.postDelayed(translateIdle, 90_000)
                    }
                }
            }
            "extractAudioStream" -> {
                val uri = call.argument<String>("videoUri")
                val outputPath = call.argument<String>("outputPath")
                if (uri == null || outputPath == null) {
                    result.error("nara_error", "Missing audio arguments", null)
                    return
                }
                async(result) { movieWorker.extractAudioStream(uri, outputPath) }
            }
            "extractAudio" -> {
                val uri = call.argument<String>("videoUri")
                val outputPath = call.argument<String>("outputPath")
                if (uri == null || outputPath == null) {
                    result.error("nara_error", "Missing audio arguments", null)
                    return
                }
                async(result) {
                    mapOf("path" to movieWorker.extractAudio(uri, outputPath))
                }
            }
            "detectScenes" -> {
                val uri = call.argument<String>("videoUri")
                val thumbDir = call.argument<String>("thumbDir")
                    ?: File(context.cacheDir, "scenes").absolutePath
                if (uri == null) {
                    result.error("nara_error", "Missing videoUri", null)
                    return
                }
                async(result) {
                    val threshold = (call.argument<Number>("threshold")?.toDouble() ?: 0.32)
                        .coerceIn(0.05, 0.9)
                    val maxScenes = (call.argument<Number>("maxScenes")?.toInt() ?: 24)
                        .coerceIn(2, 80)
                    sceneDetector.detect(uri, thumbDir, maxScenes, threshold)
                }
            }
            "renderRecap" -> {
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                async(result) { renderRecapImpl(args) }
            }
            "streamCopyRecap" -> {
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                async(result) { streamCopyImpl(args) }
            }
            "cancelRecap" -> {
                recapRenderer.cancel()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private data class SubtitleSample(
        val startMs: Long,
        var endMs: Long,
        val text: String,
    )

    private fun extractSubtitles(uri: String): List<Map<String, Any?>> {
        val extractor = MediaExtractor()
        try {
            if (uri.startsWith("content://")) {
                extractor.setDataSource(context, Uri.parse(uri), null)
            } else {
                extractor.setDataSource(uri.removePrefix("file://"))
            }
            var trackIndex = -1
            var mime = ""
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val candidate = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (candidate == "application/x-subrip" ||
                    candidate == "text/x-ssa" ||
                    candidate == "text/vtt" ||
                    candidate == "application/x-mp4-vtt" ||
                    candidate == "application/x-quicktime-tx3g" ||
                    candidate == "application/ttml+xml" ||
                    candidate.startsWith("text/")
                ) {
                    trackIndex = index
                    mime = candidate
                    break
                }
            }
            if (trackIndex < 0) return emptyList()

            extractor.selectTrack(trackIndex)
            val buffer = ByteBuffer.allocate(512 * 1024)
            val samples = mutableListOf<SubtitleSample>()
            while (true) {
                val size = extractor.readSampleData(buffer, 0)
                if (size < 0) break
                val time = extractor.sampleTime
                if (time < 0) break
                buffer.position(0)
                val bytes = ByteArray(size)
                buffer.get(bytes)
                val sample = parseSubtitleSample(bytes, mime, time / 1000)
                if (sample != null && sample.text.isNotBlank()) samples.add(sample)
                extractor.advance()
            }
            for (index in samples.indices) {
                if (samples[index].endMs <= samples[index].startMs) {
                    samples[index].endMs = if (index + 1 < samples.size) {
                        samples[index + 1].startMs
                    } else {
                        samples[index].startMs + 3_000
                    }
                }
            }
            return samples.map { sample ->
                mapOf(
                    "startMs" to sample.startMs,
                    "endMs" to sample.endMs,
                    "text" to sample.text,
                )
            }
        } finally {
            extractor.release()
        }
    }

    private fun parseSubtitleSample(
        bytes: ByteArray,
        mime: String,
        sampleTimeMs: Long,
    ): SubtitleSample? {
        var raw = when {
            mime == "application/x-quicktime-tx3g" && bytes.size > 2 -> {
                val length = ((bytes[0].toInt() and 0xff) shl 8) or
                    (bytes[1].toInt() and 0xff)
                val end = min(bytes.size, 2 + length)
                String(bytes, 2, maxOf(0, end - 2), StandardCharsets.UTF_8)
            }
            mime == "application/x-mp4-vtt" -> wvttPayload(bytes)
            else -> String(bytes, StandardCharsets.UTF_8)
        }
        raw = raw.replace("\r", "").trim()
        if (raw.isEmpty()) return null

        // SRT block with its own timestamps.
        if (raw.contains("-->")) {
            val lines = raw.split('\n').map { it.trim() }.filter { it.isNotEmpty() }
            val timing = lines.firstOrNull { it.contains("-->") }
            if (timing != null) {
                val parts = timing.split("-->")
                val start = parseSrtTimestamp(parts[0].trim())
                val end = parseSrtTimestamp(parts.getOrNull(1)?.trim() ?: "")
                val text = lines.dropWhile { it != timing }.drop(1).joinToString("\n")
                if (start != null && text.isNotBlank()) {
                    return SubtitleSample(start, end ?: 0L, cleanSubtitleText(text))
                }
            }
        }

        // ASS dialogue line.
        if (raw.startsWith("Dialogue:")) {
            val fields = raw.removePrefix("Dialogue:").split(',')
            if (fields.size >= 10) {
                val start = parseAssTimestamp(fields[1].trim())
                val end = parseAssTimestamp(fields[2].trim())
                val text = fields.drop(9).joinToString(",")
                if (start != null) {
                    return SubtitleSample(start, end ?: 0L, cleanSubtitleText(text))
                }
            }
        }

        val text = cleanSubtitleText(raw)
        if (text.isBlank()) return null
        return SubtitleSample(sampleTimeMs, 0L, text)
    }

    private fun wvttPayload(bytes: ByteArray): String {
        val needle = byteArrayOf('p'.code.toByte(), 'a'.code.toByte(), 'y'.code.toByte(), 'l'.code.toByte())
        outer@ for (index in 0..(bytes.size - 8)) {
            var match = true
            for (offset in needle.indices) {
                if (bytes[index + offset] != needle[offset]) {
                    match = false
                    break
                }
            }
            if (!match) continue
            val length = ((bytes[index + 4].toInt() and 0xff) shl 24) or
                ((bytes[index + 5].toInt() and 0xff) shl 16) or
                ((bytes[index + 6].toInt() and 0xff) shl 8) or
                (bytes[index + 7].toInt() and 0xff)
            val start = index + 8
            val end = min(bytes.size, start + length)
            if (start >= end) return ""
            return String(bytes, start, end - start, StandardCharsets.UTF_8)
        }
        return ""
    }

    private fun cleanSubtitleText(value: String): String =
        value
            .replace(Regex("\\{[^}]*\\}"), "")
            .replace(Regex("<[^>]+>"), "")
            .replace("\\N", "\n")
            .replace("\\n", "\n")
            .replace("&nbsp;", " ")
            .trim()

    private fun parseSrtTimestamp(value: String): Long? {
        val match = Regex("(\\d+):(\\d+):(\\d+)[,.](\\d+)").find(value) ?: return null
        val (hours, minutes, seconds, millis) = match.destructured
        return hours.toLong() * 3_600_000 + minutes.toLong() * 60_000 +
            seconds.toLong() * 1_000 + millis.padEnd(3, '0').take(3).toLong()
    }

    private fun parseAssTimestamp(value: String): Long? {
        val match = Regex("(\\d+):(\\d+):(\\d+)[.](\\d+)").find(value) ?: return null
        val (hours, minutes, seconds, centis) = match.destructured
        return hours.toLong() * 3_600_000 + minutes.toLong() * 60_000 +
            seconds.toLong() * 1_000 + centis.padEnd(2, '0').take(2).toLong() * 10
    }

    private fun videoInfo(uri: String): Map<String, Any?> {
        val retriever = MediaMetadataRetriever()
        return try {
            if (uri.startsWith("content://")) {
                retriever.setDataSource(context, Uri.parse(uri))
            } else {
                retriever.setDataSource(uri.removePrefix("file://"))
            }
            mapOf(
                "durationMs" to (retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_DURATION
                )?.toLongOrNull() ?: 0L),
                "width" to (retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH
                )?.toIntOrNull() ?: 0),
                "height" to (retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT
                )?.toIntOrNull() ?: 0),
                "hasAudio" to (retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO
                ) == "yes"),
            )
        } finally {
            retriever.release()
        }
    }

    private fun renderRecapImpl(args: Map<*, *>): Map<String, Any?> {
        val videoUri = args["videoUri"] as? String
            ?: throw IllegalArgumentException("videoUri is required")
        val outputPath = args["outputPath"] as? String
            ?: throw IllegalArgumentException("outputPath is required")
        val segments = (args["segments"] as? List<*> ?: emptyList<Any>()).mapNotNull { raw ->
            val map = raw as? Map<*, *> ?: return@mapNotNull null
            val start = (map["startMs"] as? Number)?.toLong() ?: return@mapNotNull null
            val end = (map["endMs"] as? Number)?.toLong() ?: return@mapNotNull null
            RecapRenderer.Segment(start, end, map["text"] as? String ?: "")
        }
        if (segments.isEmpty()) throw IllegalArgumentException("no recap segments")
        val request = RecapRenderer.Request(
            videoUri = videoUri,
            outputPath = outputPath,
            segments = segments,
            width = (args["width"] as? Number)?.toInt() ?: 1080,
            height = (args["height"] as? Number)?.toInt() ?: 1920,
            title = args["title"] as? String ?: "",
            watermark = args["watermark"] as? String ?: "",
            narrationPath = args["narrationPath"] as? String,
            narrationMs = (args["narrationMs"] as? Number)?.toLong() ?: 0L,
            musicPath = args["musicPath"] as? String,
            musicVolume = (args["musicVolume"] as? Number)?.toFloat() ?: 0.35f,
            fontAsset = args["fontAsset"] as? String,
            subtitlePosition = args["subtitlePosition"] as? String ?: "bottom",
            subtitleAlign = args["subtitleAlign"] as? String ?: "center",
            subtitleSize = (args["subtitleSize"] as? Number)?.toFloat() ?: 0.052f,
            subtitleMaxLines = (args["subtitleMaxLines"] as? Number)?.toInt() ?: 2,
            backgroundOpacity = (args["backgroundOpacity"] as? Number)?.toFloat() ?: 0.55f,
            textColor = (args["textColor"] as? Number)?.toInt() ?: android.graphics.Color.WHITE,
            titleColor = (args["titleColor"] as? Number)?.toInt()
                ?: android.graphics.Color.WHITE,
            titleSize = (args["titleSize"] as? Number)?.toFloat() ?: 0.045f,
            backgroundColor = (args["backgroundColor"] as? Number)?.toInt()
                ?: android.graphics.Color.BLACK,
            outlineColor = (args["outlineColor"] as? Number)?.toInt()
                ?: android.graphics.Color.BLACK,
            sourceWidth = (args["sourceWidth"] as? Number)?.toInt() ?: 0,
            sourceHeight = (args["sourceHeight"] as? Number)?.toInt() ?: 0,
            sourceHasAudio = args["sourceHasAudio"] as? Boolean ?: true,
            muteOriginal = args["muteOriginal"] as? Boolean ?: false,
            subtitleAnimation = args["subtitleAnimation"] as? String ?: "fade",
            subtitleX = (args["subtitleX"] as? Number)?.toFloat() ?: -1f,
            subtitleY = (args["subtitleY"] as? Number)?.toFloat() ?: -1f,
            subtitleScale = (args["subtitleScale"] as? Number)?.toFloat() ?: 1f,
            titleX = (args["titleX"] as? Number)?.toFloat() ?: -1f,
            titleY = (args["titleY"] as? Number)?.toFloat() ?: -1f,
            titleScale = (args["titleScale"] as? Number)?.toFloat() ?: 1f,
            watermarkX = (args["watermarkX"] as? Number)?.toFloat() ?: -1f,
            watermarkY = (args["watermarkY"] as? Number)?.toFloat() ?: -1f,
            watermarkScale = (args["watermarkScale"] as? Number)?.toFloat() ?: 1f,
            motionKeyframes = (args["motionKeyframes"] as? List<*>)?.mapNotNull { raw ->
                val map = raw as? Map<*, *> ?: return@mapNotNull null
                RecapRenderer.MotionKeyframe(
                    time = (map["time"] as? Number)?.toFloat() ?: 0f,
                    scale = (map["scale"] as? Number)?.toFloat() ?: 1f,
                    dx = (map["dx"] as? Number)?.toFloat() ?: 0f,
                    dy = (map["dy"] as? Number)?.toFloat() ?: 0f,
                    rotation = (map["rotation"] as? Number)?.toFloat() ?: 0f,
                )
            } ?: emptyList(),
            motionDurationMs = (args["motionDurationMs"] as? Number)?.toLong() ?: 2000L,
            effectIntensity = (args["effectIntensity"] as? Number)?.toFloat() ?: 0.7f,
            effects = (args["effects"] as? List<*>)?.mapNotNull { it as? String }
                ?: emptyList(),
            overlays = (args["overlays"] as? List<*>)
                ?.mapNotNull { it as? Map<*, *> }
                ?.map { map -> map.entries.associate { (key, value) -> key.toString() to value } }
                ?: emptyList(),
            onProgress = { percent, stage ->
                emit(mapOf("type" to "recapProgress", "index" to percent, "message" to stage))
            },
        )
        return recapRenderer.render(request)
    }

    private fun streamCopyImpl(args: Map<*, *>): Map<String, Any?> {
        val videoUri = args["videoUri"] as? String
            ?: throw IllegalArgumentException("videoUri is required")
        val outputPath = args["outputPath"] as? String
            ?: throw IllegalArgumentException("outputPath is required")
        val segments = (args["segments"] as? List<*> ?: emptyList<Any>()).mapNotNull { raw ->
            val map = raw as? Map<*, *> ?: return@mapNotNull null
            val start = (map["startMs"] as? Number)?.toLong() ?: return@mapNotNull null
            val end = (map["endMs"] as? Number)?.toLong() ?: return@mapNotNull null
            StreamCopyRenderer.Segment(start, end)
        }
        if (segments.isEmpty()) throw IllegalArgumentException("no recap segments")
        return streamCopyRenderer.render(
            inputUri = videoUri,
            outputPath = outputPath,
            segments = segments,
            onProgress = { percent, stage ->
                emit(mapOf("type" to "recapProgress", "index" to percent, "message" to stage))
            },
        )
    }

    private fun readChunks(call: MethodCall): List<Pair<IntArray, Int>> {
        val raw = call.argument<List<Map<String, Any?>>>("chunks") ?: return emptyList()
        return raw.map { chunk ->
            val tokens = (chunk["tokens"] as List<*>).map { (it as Number).toInt() }.toIntArray()
            val style = (chunk["style"] as Number).toInt()
            Pair(tokens, style)
        }
    }

    private data class TimelineCue(
        val startMs: Int,
        val chunks: List<Pair<IntArray, Int>>
    )

    private fun readTimeline(call: MethodCall): List<TimelineCue> {
        val raw = call.argument<List<Map<String, Any?>>>("cues") ?: return emptyList()
        return raw.mapNotNull cue@ { cue ->
            val startMs = (cue["startMs"] as? Number)?.toInt() ?: 0
            val rawChunks = cue["chunks"] as? List<*> ?: return@cue null
            val chunks = rawChunks.mapNotNull chunk@ { item ->
                val map = item as? Map<*, *> ?: return@chunk null
                val tokens = (map["tokens"] as? List<*>)
                    ?.mapNotNull { (it as? Number)?.toInt() }
                    ?.toIntArray()
                    ?: return@chunk null
                val style = (map["style"] as? Number)?.toInt() ?: 0
                Pair(tokens, style)
            }
            if (chunks.isEmpty()) null else TimelineCue(startMs, chunks)
        }.sortedBy { it.startMs }
    }

    private fun loadVoice(directory: String): Map<String, Any?> {
        val folder = File(directory)
        val metadata = JSONObject(File(folder, "voice.json").readText())
        sampleRate = metadata.optInt("sample_rate", 24000)
        val rawStyles = metadata.getJSONArray("styles")
        styles = (0 until rawStyles.length()).map { index ->
            val row = rawStyles.getJSONArray(index)
            FloatArray(row.length()) { position -> row.getDouble(position).toFloat() }
        }

        encoder?.close()
        decoder?.close()
        encoder = null
        decoder = null

        val options = OrtSession.SessionOptions().apply {
            setIntraOpNumThreads(min(Runtime.getRuntime().availableProcessors(), 4))
            setInterOpNumThreads(1)
        }
        encoder = env.createSession(File(folder, "encoder.onnx").absolutePath, options)
        decoder = env.createSession(File(folder, "decoder.onnx").absolutePath, options)
        emitState("loaded")
        return mapOf(
            "sampleRate" to sampleRate,
            "styles" to styles.size,
            "encoderInputs" to encoder?.inputNames?.toList()
        )
    }

    private fun outputsOf(result: OrtSession.Result): Map<String, OnnxValue> {
        val map = HashMap<String, OnnxValue>()
        for (entry in result) {
            map[entry.key] = entry.value
        }
        return map
    }

    private fun readFloats(tensor: OnnxTensor): FloatArray {
        val buffer: FloatBuffer = tensor.floatBuffer
        val out = FloatArray(buffer.remaining())
        buffer.get(out)
        return out
    }

    private fun readLongs(tensor: OnnxTensor): LongArray {
        val buffer = tensor.longBuffer
        val out = LongArray(buffer.remaining())
        buffer.get(out)
        return out
    }

    private fun readInts(tensor: OnnxTensor): IntArray {
        val buffer: IntBuffer = tensor.intBuffer
        val out = IntArray(buffer.remaining())
        buffer.get(out)
        return out
    }

    private fun durationsOf(tensor: OnnxTensor): LongArray {
        return when (tensor.info.type) {
            ai.onnxruntime.OnnxJavaType.INT64 -> readLongs(tensor)
            ai.onnxruntime.OnnxJavaType.INT32 -> readInts(tensor).map { it.toLong() }.toLongArray()
            ai.onnxruntime.OnnxJavaType.FLOAT -> readFloats(tensor).map { it.toLong() }.toLongArray()
            else -> throw IllegalStateException("Unexpected duration tensor type")
        }
    }

    /** Encoder + duration expansion + decoder for one chunk. */
    private fun synthesiseChunk(tokens: IntArray, styleIndex: Int): FloatArray {
        val enc = encoder ?: throw IllegalStateException("Voice not loaded")
        val dec = decoder ?: throw IllegalStateException("Voice not loaded")
        if (styles.isEmpty()) throw IllegalStateException("Voice not loaded")
        val style = styles[styleIndex.coerceIn(0, styles.lastIndex)]

        val ids = LongArray(tokens.size + 2)
        for (index in tokens.indices) {
            ids[index + 1] = tokens[index].toLong()
        }

        val prosody: FloatArray
        val textFeatures: FloatArray
        val prosodyChannels: Int
        val textChannels: Int
        val durations: LongArray

        val encFeeds = HashMap<String, OnnxTensor>()
        try {
            encFeeds["tokens"] = OnnxTensor.createTensor(
                env, LongBuffer.wrap(ids), longArrayOf(1, ids.size.toLong())
            )
            encFeeds["style"] = OnnxTensor.createTensor(
                env, FloatBuffer.wrap(style), longArrayOf(1, style.size.toLong())
            )
            enc.run(encFeeds).use { result ->
                val outputs = outputsOf(result)
                val durationTensor = outputs["durations"] as? OnnxTensor
                    ?: throw IllegalStateException("Encoder returned no durations")
                val prosodyTensor = outputs["prosody"] as? OnnxTensor
                    ?: throw IllegalStateException("Encoder returned no prosody")
                val textTensor = outputs["text"] as? OnnxTensor
                    ?: throw IllegalStateException("Encoder returned no text")
                durations = durationsOf(durationTensor)
                prosody = readFloats(prosodyTensor)
                textFeatures = readFloats(textTensor)
                prosodyChannels = prosodyTensor.info.shape[1].toInt()
                textChannels = textTensor.info.shape[1].toInt()
            }
        } finally {
            for (tensor in encFeeds.values) {
                runCatching { tensor.close() }
            }
        }

        val frames = durations.size
        var total = 0L
        var shortest = Long.MAX_VALUE
        for (duration in durations) {
            if (duration < shortest) shortest = duration
            total += duration
        }
        if (shortest < 1 || total < 1 || total > 20000) {
            throw IllegalStateException("Invalid predicted duration")
        }
        val frameCount = total.toInt()

        val expandedProsody = FloatArray(prosodyChannels * frameCount)
        for (channel in 0 until prosodyChannels) {
            var at = channel * frameCount
            val row = channel * frames
            for (frame in 0 until frames) {
                val duration = durations[frame].toInt()
                java.util.Arrays.fill(expandedProsody, at, at + duration, prosody[row + frame])
                at += duration
            }
        }
        val expandedText = FloatArray(textChannels * frameCount)
        for (channel in 0 until textChannels) {
            var at = channel * frameCount
            val row = channel * frames
            for (frame in 0 until frames) {
                val duration = durations[frame].toInt()
                java.util.Arrays.fill(expandedText, at, at + duration, textFeatures[row + frame])
                at += duration
            }
        }

        val decFeeds = HashMap<String, OnnxTensor>()
        val audio: FloatArray
        try {
            decFeeds["prosody"] = OnnxTensor.createTensor(
                env, FloatBuffer.wrap(expandedProsody),
                longArrayOf(1, prosodyChannels.toLong(), frameCount.toLong())
            )
            decFeeds["text"] = OnnxTensor.createTensor(
                env, FloatBuffer.wrap(expandedText),
                longArrayOf(1, textChannels.toLong(), frameCount.toLong())
            )
            decFeeds["style"] = OnnxTensor.createTensor(
                env, FloatBuffer.wrap(style), longArrayOf(1, style.size.toLong())
            )
            dec.run(decFeeds).use { result ->
                var samples: FloatArray? = null
                for (entry in result) {
                    val value = entry.value
                    if (value is OnnxTensor) {
                        samples = readFloats(value)
                        break
                    }
                }
                audio = samples ?: throw IllegalStateException("Decoder returned no audio")
            }
        } finally {
            for (tensor in decFeeds.values) {
                runCatching { tensor.close() }
            }
        }

        if (audio.size < 2400) throw IllegalStateException("The model produced invalid audio")
        for (sample in audio) {
            if (!sample.isFinite()) throw IllegalStateException("The model produced invalid audio")
        }
        return audio
    }

    private fun toPcm16(samples: FloatArray): ShortArray {
        val pcm = ShortArray(samples.size)
        for (index in samples.indices) {
            val value = samples[index].coerceIn(-1f, 1f)
            pcm[index] = (value * if (value < 0f) 32768f else 32767f).toInt().toShort()
        }
        return pcm
    }

    /**
     * Drop the decoder's long leading/trailing silence without clipping the
     * natural decay of the last syllable. The model often emits ~0.4 s of tail
     * silence; keeping only a few frames of it made the final word sound cut.
     */
    private fun trimSilence(
        samples: FloatArray,
        keepStartMs: Int = 20,
        keepEndMs: Int = 250,
    ): FloatArray {
        val threshold = 0.003f
        var first = 0
        while (first < samples.size && abs(samples[first]) < threshold) first++
        var last = samples.size - 1
        while (last >= first && abs(samples[last]) < threshold) last--
        if (first > last) return FloatArray(0)
        val startKeep = sampleRate * keepStartMs / 1000
        val endKeep = sampleRate * keepEndMs / 1000
        val start = (first - startKeep).coerceAtLeast(0)
        val end = (last + endKeep).coerceAtMost(samples.lastIndex)
        return samples.copyOfRange(start, end + 1)
    }

    private fun speakImpl(chunks: List<Pair<IntArray, Int>>, speed: Float) {
        stopPlayback()
        stopRequested = false

        val minBuffer = AudioTrack.getMinBufferSize(
            sampleRate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT
        )
        val bufferSize = max(minBuffer * 2, sampleRate)
        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(sampleRate)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()
        val player = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .setAudioFormat(format)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(bufferSize)
            .build()
        track = player
        speaking = true
        emitState("speaking")

        try {
            player.play()
            if (speed != 1f) {
                runCatching { player.playbackParams = player.playbackParams.setSpeed(speed) }
            }
            val gap = ShortArray(sampleRate / 5)
            var framesWritten = 0L
            for ((index, item) in chunks.withIndex()) {
                if (stopRequested) break
                val startedAt = System.currentTimeMillis()
                val pcm = toPcm16(
                    trimSilence(
                        synthesiseChunk(item.first, item.second),
                        keepEndMs = if (index == chunks.lastIndex) 250 else 40,
                    )
                )
                var offset = 0
                while (offset < pcm.size && !stopRequested) {
                    val written = player.write(
                        pcm, offset, pcm.size - offset, AudioTrack.WRITE_BLOCKING
                    )
                    if (written < 0) break
                    if (written == 0) {
                        Thread.sleep(5)
                        continue
                    }
                    offset += written
                    framesWritten += written
                }
                if (index < chunks.lastIndex && !stopRequested) {
                    var gapOffset = 0
                    while (gapOffset < gap.size && !stopRequested) {
                        val written = player.write(
                            gap, gapOffset, gap.size - gapOffset, AudioTrack.WRITE_BLOCKING
                        )
                        if (written < 0) break
                        if (written == 0) {
                            Thread.sleep(5)
                            continue
                        }
                        gapOffset += written
                        framesWritten += written
                    }
                }
                emit(
                    mapOf(
                        "type" to "progress",
                        "index" to index,
                        "total" to chunks.size,
                        "elapsedMs" to (System.currentTimeMillis() - startedAt)
                    )
                )
            }
            awaitDrain(player, framesWritten)
        } catch (error: Throwable) {
            emitState("error", error.message ?: error.toString())
        } finally {
            speaking = false
            runCatching { player.stop() }
            player.release()
            track = null
            if (!stopRequested) emitState("done")
        }
    }

    private fun speakTimelineImpl(cues: List<TimelineCue>) {
        stopPlayback()
        stopRequested = false

        val minBuffer = AudioTrack.getMinBufferSize(
            sampleRate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT
        )
        val bufferSize = max(minBuffer * 2, sampleRate)
        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(sampleRate)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()
        val player = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .setAudioFormat(format)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(bufferSize)
            .build()
        track = player
        speaking = true
        emitState("speaking")

        try {
            player.play()
            var currentMs = 0L
            var framesWritten = 0L
            for ((index, cue) in cues.withIndex()) {
                if (stopRequested) break
                val gapMs = cue.startMs - currentMs
                if (gapMs > 0) {
                    val silence = (gapMs * sampleRate / 1000).toInt()
                    writeSilenceToTrack(player, silence)
                    framesWritten += silence
                    currentMs += gapMs
                }
                val audio = renderSamples(cue.chunks, 1.0f)
                val pcm = AudioConverter.floatToPcm16(audio)
                var offset = 0
                while (offset < pcm.size && !stopRequested) {
                    val written = player.write(
                        pcm, offset, pcm.size - offset, AudioTrack.WRITE_BLOCKING
                    )
                    if (written < 0) break
                    if (written == 0) {
                        Thread.sleep(5)
                        continue
                    }
                    offset += written
                    framesWritten += written
                }
                currentMs += audio.size.toLong() * 1000 / sampleRate
                emit(
                    mapOf(
                        "type" to "progress",
                        "index" to index,
                        "total" to cues.size,
                        "elapsedMs" to currentMs
                    )
                )
            }
            awaitDrain(player, framesWritten)
        } catch (error: Throwable) {
            emitState("error", error.message ?: error.toString())
        } finally {
            speaking = false
            runCatching { player.stop() }
            player.release()
            track = null
            if (!stopRequested) emitState("done")
        }
    }

    /**
     * Wait until the audio written to the track has actually played. Releasing
     * the track right after the last write dropped the buffered tail of short
     * sentences, which sounded like the final word was cut off.
     */
    private fun awaitDrain(player: AudioTrack, frames: Long) {
        if (frames <= 0 || stopRequested) return
        val deadline = System.currentTimeMillis() + 5_000
        while (!stopRequested &&
            player.playbackHeadPosition.toLong() < frames &&
            System.currentTimeMillis() < deadline
        ) {
            Thread.sleep(20)
        }
    }

    private fun writeSilenceToTrack(player: AudioTrack, samples: Int) {
        if (samples <= 0) return
        val zeros = ShortArray(minOf(4096, samples))
        var remaining = samples
        while (remaining > 0 && !stopRequested) {
            val count = minOf(remaining, zeros.size)
            val written = player.write(zeros, 0, count, AudioTrack.WRITE_BLOCKING)
            if (written < 0) break
            if (written == 0) {
                Thread.sleep(5)
                continue
            }
            remaining -= written
        }
    }

    private fun stopPlayback() {
        stopRequested = true
        speaking = false
        track?.let { player ->
            runCatching { player.pause() }
            runCatching { player.flush() }
        }
        if (stopRequested) emitState("stopped")
    }

    private fun renderWavImpl(
        chunks: List<Pair<IntArray, Int>>,
        path: String,
        speed: Float
    ): Map<String, Any?> {
        val output = renderSamples(chunks, speed)
        val file = File(path)
        file.parentFile?.mkdirs()
        writeWav(file, output, sampleRate)
        emitState("done")
        return mapOf(
            "path" to file.absolutePath,
            "seconds" to output.size.toDouble() / sampleRate,
            "bytes" to file.length()
        )
    }

    private fun renderMp3Impl(
        chunks: List<Pair<IntArray, Int>>,
        path: String,
        speed: Float,
        bitrate: Int
    ): Map<String, Any?> {
        val output = renderSamples(chunks, speed)
        val file = File(path)
        file.parentFile?.mkdirs()
        AudioConverter.encodeMp3(output, sampleRate, file, bitrate)
        emitState("done")
        return mapOf(
            "path" to file.absolutePath,
            "seconds" to output.size.toDouble() / sampleRate,
            "bytes" to file.length()
        )
    }

    /**
     * Renders the original PCM once, writes a lossless WAV and encodes the MP3
     * from that exact same FloatArray. This is the diagnostic path for comparing
     * the model output with the compressed export.
     */
    private fun renderBothImpl(
        chunks: List<Pair<IntArray, Int>>,
        wavPath: String,
        mp3Path: String,
        speed: Float,
        bitrate: Int
    ): Map<String, Any?> {
        val output = renderSamples(chunks, speed)
        val wav = File(wavPath)
        wav.parentFile?.mkdirs()
        writeWav(wav, output, sampleRate)
        val mp3 = File(mp3Path)
        mp3.parentFile?.mkdirs()
        AudioConverter.encodeMp3(output, sampleRate, mp3, bitrate)
        emitState("done")
        return mapOf(
            "wavPath" to wav.absolutePath,
            "mp3Path" to mp3.absolutePath,
            "seconds" to output.size.toDouble() / sampleRate,
            "wavBytes" to wav.length(),
            "mp3Bytes" to mp3.length()
        )
    }

    /**
     * Streams SRT cues into a WAV and an MP3. Silence is written for each gap
     * so a cue starts at its subtitle time; if a cue overruns, the next cue
     * starts immediately after it.
     */
    private fun renderTimelineBothImpl(
        cues: List<TimelineCue>,
        wavPath: String,
        mp3Path: String,
        bitrate: Int
    ): Map<String, Any?> {
        val wavFile = File(wavPath)
        val mp3File = File(mp3Path)
        wavFile.parentFile?.mkdirs()
        mp3File.parentFile?.mkdirs()
        val wav = WavStreamWriter(wavFile, sampleRate)
        val mp3 = AudioConverter.Mp3MonoStreamEncoder(sampleRate, mp3File, bitrate)
        var currentMs = 0L
        try {
            for (cue in cues) {
                val gapMs = cue.startMs - currentMs
                if (gapMs > 0) {
                    val silence = (gapMs * sampleRate / 1000).toInt()
                    wav.writeSilence(silence)
                    mp3.writeSilence(silence)
                    currentMs += gapMs
                }
                val audio = renderSamples(cue.chunks, 1.0f)
                val pcm = AudioConverter.floatToPcm16(audio)
                wav.writePcm16(pcm)
                mp3.writePcm16(pcm)
                currentMs += audio.size.toLong() * 1000 / sampleRate
            }
        } finally {
            wav.close()
            mp3.close()
        }
        emitState("done")
        return mapOf(
            "wavPath" to wavFile.absolutePath,
            "mp3Path" to mp3File.absolutePath,
            "seconds" to currentMs / 1000.0,
            "wavBytes" to wavFile.length(),
            "mp3Bytes" to mp3File.length()
        )
    }

    private fun mixWavsImpl(
        wavA: String,
        wavB: String,
        wavPath: String,
        mp3Path: String,
        bitrate: Int,
    ): Map<String, Any?> {
        val (a, rateA) = WavReader.read(File(wavA))
        val (b, rateB) = WavReader.read(File(wavB))
        val rate = if (rateA > 0) rateA else rateB
        val total = max(a.size, b.size)
        val wavFile = File(wavPath)
        val mp3File = File(mp3Path)
        wavFile.parentFile?.mkdirs()
        mp3File.parentFile?.mkdirs()
        val wav = WavStreamWriter(wavFile, rate)
        val mp3 = AudioConverter.Mp3MonoStreamEncoder(rate, mp3File, bitrate)
        try {
            var index = 0
            val block = 4096
            while (index < total) {
                val count = min(block, total - index)
                val pcm = ShortArray(count)
                for (offset in 0 until count) {
                    val left = if (index + offset < a.size) a[index + offset] else 0f
                    val right = if (index + offset < b.size) b[index + offset] else 0f
                    val mixed = (left + right).coerceIn(-1f, 1f)
                    pcm[offset] = (mixed * 32767f).toInt().toShort()
                }
                wav.writePcm16(pcm)
                mp3.writePcm16(pcm)
                index += count
            }
        } finally {
            wav.close()
            mp3.close()
        }
        return mapOf(
            "wavPath" to wavFile.absolutePath,
            "mp3Path" to mp3File.absolutePath,
            "seconds" to total.toDouble() / rate,
            "wavBytes" to wavFile.length(),
            "mp3Bytes" to mp3File.length(),
        )
    }

    /** Renders every chunk, joins them with a short pause and applies the speed. */
    private fun renderSamples(
        chunks: List<Pair<IntArray, Int>>,
        speed: Float
    ): FloatArray {
        val gapSize = sampleRate / 5
        val rendered = ArrayList<FloatArray>(chunks.size)
        var total = 0
        for ((index, item) in chunks.withIndex()) {
            val samples = trimSilence(
                synthesiseChunk(item.first, item.second),
                keepEndMs = if (index == chunks.lastIndex) 250 else 40,
            )
            rendered.add(samples)
            total += samples.size
        }
        total += gapSize * max(0, chunks.size - 1)

        val merged = FloatArray(total)
        var at = 0
        for ((index, samples) in rendered.withIndex()) {
            System.arraycopy(samples, 0, merged, at, samples.size)
            at += samples.size
            if (index < rendered.lastIndex) at += gapSize
        }

        return resample(merged, speed)
    }

    /** Playback speed for exports, by linear interpolation (pitch shifts). */
    private fun resample(samples: FloatArray, speed: Float): FloatArray {
        if (speed == 1f || samples.isEmpty()) return samples
        val count = (samples.size / speed).toInt().coerceAtLeast(1)
        val out = FloatArray(count)
        for (index in 0 until count) {
            val position = index * speed
            val first = position.toInt().coerceIn(0, samples.lastIndex)
            val second = min(first + 1, samples.lastIndex)
            val fraction = position - first
            out[index] = samples[first] * (1 - fraction) + samples[second] * fraction
        }
        return out
    }

    private fun writeWav(file: File, samples: FloatArray, rate: Int) {
        val dataSize = samples.size * 2
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray())
        header.putInt(36 + dataSize)
        header.put("WAVE".toByteArray())
        header.put("fmt ".toByteArray())
        header.putInt(16)
        header.putShort(1)
        header.putShort(1)
        header.putInt(rate)
        header.putInt(rate * 2)
        header.putShort(2)
        header.putShort(16)
        header.put("data".toByteArray())
        header.putInt(dataSize)

        FileOutputStream(file).use { stream ->
            stream.write(header.array())
            val pcm = ByteBuffer.allocate(dataSize).order(ByteOrder.LITTLE_ENDIAN)
            for (sample in samples) {
                val value = sample.coerceIn(-1f, 1f)
                pcm.putShort((value * if (value < 0f) 32768f else 32767f).toInt().toShort())
            }
            stream.write(pcm.array())
            stream.flush()
        }
    }

    private class WavStreamWriter(
        file: File,
        private val sampleRate: Int
    ) : Closeable {
        private val raf = RandomAccessFile(file, "rw")
        private var dataBytes = 0L

        init {
            raf.setLength(0)
            raf.write(ByteArray(44))
        }

        fun writePcm16(pcm: ShortArray, count: Int = pcm.size) {
            val bytes = ByteArray(count * 2)
            var at = 0
            for (index in 0 until count) {
                val value = pcm[index].toInt()
                bytes[at++] = (value and 0xFF).toByte()
                bytes[at++] = ((value shr 8) and 0xFF).toByte()
            }
            raf.write(bytes)
            dataBytes += bytes.size
        }

        fun writeSilence(samples: Int) {
            if (samples <= 0) return
            val zeros = ShortArray(minOf(4096, samples))
            var remaining = samples
            while (remaining > 0) {
                val count = minOf(remaining, zeros.size)
                writePcm16(zeros, count)
                remaining -= count
            }
        }

        override fun close() {
            raf.seek(0)
            val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
            header.put("RIFF".toByteArray())
            header.putInt((36 + dataBytes).toInt())
            header.put("WAVE".toByteArray())
            header.put("fmt ".toByteArray())
            header.putInt(16)
            header.putShort(1)
            header.putShort(1)
            header.putInt(sampleRate)
            header.putInt(sampleRate * 2)
            header.putShort(2)
            header.putShort(16)
            header.put("data".toByteArray())
            header.putInt(dataBytes.toInt())
            raf.write(header.array())
            raf.close()
        }
    }

    private fun saveToDownloads(
        source: File,
        displayName: String,
        mimeType: String
    ): Map<String, Any?> {
        if (!source.exists() || source.length() <= 0L) {
            throw IllegalArgumentException("Source file is missing or empty")
        }
        val safeName = sanitizeFileName(displayName)
        val folder = when {
            mimeType.startsWith("audio/") -> "zero-recap/audio"
            mimeType.startsWith("video/") -> "zero-recap/video"
            mimeType.contains("subrip", true) || mimeType.startsWith("text/") ->
                "zero-recap/srt"
            else -> "zero-recap"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // First the app folder, then the Downloads root. Some OEMs reject a
            // RELATIVE_PATH that does not exist yet, so both are attempted.
            var lastError: Throwable? = null
            for (relative in listOf(
                Environment.DIRECTORY_DOWNLOADS + "/" + folder,
                Environment.DIRECTORY_DOWNLOADS + "/zero-recap",
                Environment.DIRECTORY_DOWNLOADS,
            )) {
                try {
                    return saveWithMediaStore(source, safeName, mimeType, relative)
                } catch (error: Throwable) {
                    lastError = error
                }
            }
            val fallback = appDownloadsFile(safeName, folder)
            source.copyTo(fallback, overwrite = true)
            return mapOf(
                "path" to fallback.absolutePath,
                "uri" to fallback.absolutePath,
                "fallback" to true,
                "reason" to (lastError?.message ?: "MediaStore unavailable"),
            )
        }

        @Suppress("DEPRECATION")
        val legacyFolder = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            folder
        )
        if (!legacyFolder.exists() && !legacyFolder.mkdirs()) {
            val fallback = appDownloadsFile(safeName, folder)
            source.copyTo(fallback, overwrite = true)
            return mapOf(
                "path" to fallback.absolutePath,
                "uri" to fallback.absolutePath,
                "fallback" to true,
                "reason" to "Cannot create Downloads/$folder",
            )
        }
        val target = File(legacyFolder, safeName)
        source.inputStream().use { input ->
            target.outputStream().use { output -> input.copyTo(output) }
        }
        return mapOf(
            "path" to target.absolutePath,
            "uri" to target.absolutePath
        )
    }

    /** MediaStore.Downloads write with a pending flag, for Android 10+. */
    private fun saveWithMediaStore(
        source: File,
        displayName: String,
        mimeType: String,
        relativePath: String,
    ): Map<String, Any?> {
        val resolver = context.contentResolver
        val collection = MediaStore.Downloads.getContentUri(
            MediaStore.VOLUME_EXTERNAL_PRIMARY,
        )
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(collection, values)
            ?: throw IllegalStateException("Cannot create a Downloads entry")
        try {
            resolver.openOutputStream(uri)?.use { output ->
                source.inputStream().use { input -> input.copyTo(output) }
            } ?: throw IllegalStateException("Cannot open the Downloads entry")
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (error: Throwable) {
            runCatching { resolver.delete(uri, null, null) }
            throw error
        }
        return mapOf(
            "path" to "$relativePath/$displayName",
            "uri" to uri.toString(),
        )
    }

    /** App-specific Downloads folder; needs no storage permission. */
    private fun appDownloadsFile(name: String, subfolder: String): File {
        val root = File(
            context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: context.filesDir,
            subfolder,
        )
        root.mkdirs()
        return File(root, name)
    }

    private fun sanitizeFileName(name: String): String {
        val cleaned = name.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim()
        val safe = cleaned.ifEmpty {
            "nara-${System.currentTimeMillis()}.wav"
        }
        return if (safe.length > 120) safe.takeLast(120) else safe
    }

    private fun share(path: String) {
        val file = File(path)
        val uri = FileProvider.getUriForFile(
            context, "${context.packageName}.fileprovider", file
        )
        val mime = when {
            path.endsWith(".mp3", ignoreCase = true) -> "audio/mpeg"
            path.endsWith(".mp4", ignoreCase = true) -> "video/mp4"
            path.endsWith(".srt", ignoreCase = true) -> "application/x-subrip"
            path.endsWith(".json", ignoreCase = true) -> "application/json"
            else -> "audio/wav"
        }
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val chooser = Intent.createChooser(intent, "ဖိုင် မျှဝေရန်")
        chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(chooser)
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { stream ->
            val buffer = ByteArray(1 shl 16)
            while (true) {
                val read = stream.read(buffer)
                if (read <= 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private fun directoryBytes(file: File): Long {
        if (!file.exists()) return 0
        if (file.isFile) return file.length()
        var total = 0L
        file.listFiles()?.forEach { child -> total += directoryBytes(child) }
        return total
    }

    fun release() {
        stopPlayback()
        runCatching { toneColorEngine?.close() }
        toneColorEngine = null
        runCatching { encoder?.close() }
        runCatching { decoder?.close() }
        runCatching { movieWorker.close() }
        main.removeCallbacks(translateIdle)
        runCatching { translationManager?.close() }
        translationManager = null
        executor.shutdown()
    }

    private fun toneColor(): ToneColorEngine {
        var engine = toneColorEngine
        if (engine == null) {
            val root = cloneModelStore.dir
            engine = ToneColorEngine(
                File(root, "tone_extract.onnx"),
                File(root, "tone_color.onnx"),
                min(Runtime.getRuntime().availableProcessors(), 4),
            )
            toneColorEngine = engine
        }
        return engine
    }
}

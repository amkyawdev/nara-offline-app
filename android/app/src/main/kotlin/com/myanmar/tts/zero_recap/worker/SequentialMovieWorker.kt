package com.myanmar.tts.zero_recap.worker

import android.content.Context
import com.myanmar.tts.zero_recap.audio.AudioStreamExtractor
import com.myanmar.tts.zero_recap.audio.FFmpegExtractor
import com.myanmar.tts.zero_recap.asr.NaraSarEngine
import com.myanmar.tts.zero_recap.memory.MemoryController
import com.myanmar.tts.zero_recap.memory.ModelLifecycleManager
import com.myanmar.tts.zero_recap.subtitle.SubtitleAligner

/**
 * Runs the movie pipeline one stage at a time: audio → ASR → aligned cues.
 * The ASR graph is unloaded after a short idle period, and the audio window is
 * sized from the phone's heap, so long movies stay memory-light.
 */
class SequentialMovieWorker(context: Context) {

    private val asr = NaraSarEngine(context)
    private val lifecycle = ModelLifecycleManager(asr)
    private val memory = MemoryController()
    private val aligner = SubtitleAligner()
    private val extractor = FFmpegExtractor(context)
    private val streamExtractor = AudioStreamExtractor(context)

    fun transcribe(
        videoUri: String,
        modelDir: String,
        onProgress: (Int, String) -> Unit,
    ): List<Map<String, Any?>> {
        asr.chunkSeconds = memory.chunkSeconds
        lifecycle.cancel()
        try {
            return aligner.align(asr.transcribe(videoUri, modelDir, onProgress))
        } finally {
            lifecycle.touch()
        }
    }

    fun extractAudio(videoUri: String, outputPath: String): String =
        extractor.extractToWav(videoUri, outputPath)

    /** Fast path: copy the encoded audio track without decoding it. */
    fun extractAudioStream(videoUri: String, outputPath: String): Map<String, Any?> =
        streamExtractor.extract(videoUri, outputPath)

    fun close() = lifecycle.close()
}

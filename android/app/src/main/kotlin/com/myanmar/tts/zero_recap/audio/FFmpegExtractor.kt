package com.myanmar.tts.zero_recap.audio

import android.content.Context
import com.myanmar.tts.core.BurmeseAsr

/**
 * Turns a movie URI into a 16 kHz mono WAV.
 *
 * The APK ships no FFmpeg binary (it would add tens of MB). This uses the same
 * Android MediaExtractor/MediaCodec path as the on-device ASR, which keeps the
 * download small and works offline.
 */
class FFmpegExtractor(private val context: Context) {

    private val decoder = BurmeseAsr(context)

    fun extractToWav(videoUri: String, outputPath: String): String =
        decoder.extractAudio(videoUri, outputPath)
}

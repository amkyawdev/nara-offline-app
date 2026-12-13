package com.myanmar.tts.zero_recap.asr

/** Converts ASR sample/frame positions into subtitle milliseconds. */
class TimestampManager(private val sampleRate: Int = 16_000) {

    fun samplesToMs(samples: Long): Long =
        if (sampleRate <= 0) 0 else samples * 1000L / sampleRate

    fun frameSeconds(samples: Int, frames: Int): Double =
        if (frames <= 0 || sampleRate <= 0) 0.0
        else (samples.toDouble() / sampleRate) / frames
}

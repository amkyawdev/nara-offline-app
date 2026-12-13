package com.myanmar.tts.core

import kotlin.math.sqrt

/**
 * Lightweight autocorrelation pitch tracker used to guess whether a subtitle
 * cue was spoken by a male or female voice. It runs on 8 kHz decimated audio
 * with a 100 ms hop, so it costs very little on top of the ASR decode.
 */
object PitchAnalyzer {

    fun analyze(samples: FloatArray, sampleRate: Int = 16_000): List<Pair<Long, Float>> {
        if (sampleRate <= 0 || samples.size < sampleRate / 2) return emptyList()
        val step = 2
        val rate = sampleRate / step
        val down = FloatArray(samples.size / step) { index ->
            val a = samples[index * step]
            val b = if (index * step + 1 < samples.size) samples[index * step + 1] else a
            (a + b) / 2f
        }
        val frame = rate * 40 / 1000
        val hop = rate * 100 / 1000
        val minLag = rate / 350
        val maxLag = rate / 70
        if (frame <= maxLag + 2) return emptyList()

        val out = mutableListOf<Pair<Long, Float>>()
        var start = 0
        while (start + frame <= down.size) {
            var energy = 0.0
            for (index in start until start + frame) {
                energy += down[index] * down[index]
            }
            val rms = sqrt(energy / frame)
            if (rms > 0.01) {
                var bestLag = 0
                var best = 0.0
                for (lag in minLag..maxLag) {
                    var corr = 0.0
                    var left = 0.0
                    var right = 0.0
                    for (index in 0 until frame - lag) {
                        val a = down[start + index]
                        val b = down[start + index + lag]
                        corr += a * b
                        left += a * a
                        right += b * b
                    }
                    val norm = if (left > 0 && right > 0) corr / sqrt(left * right) else 0.0
                    if (norm > best) {
                        best = norm
                        bestLag = lag
                    }
                }
                if (bestLag > 0 && best > 0.35) {
                    out.add((start * 1000L / rate) to (rate.toFloat() / bestLag))
                }
            }
            start += hop
        }
        return out
    }
}

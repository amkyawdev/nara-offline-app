package com.myanmar.tts.core

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/** Small windowed-sinc resampler for 24 kHz <-> 22.05 kHz conversion. */
object Resampler {

    private const val HALF_TAPS = 8

    fun resample(input: FloatArray, from: Int, to: Int): FloatArray {
        if (input.isEmpty() || from == to) return input.copyOf()
        val ratio = to.toDouble() / from
        val outLength = maxOf(1, (input.size * ratio).roundToInt())
        val out = FloatArray(outLength)
        val cutoff = min(1.0, ratio) * 0.95

        for (i in 0 until outLength) {
            val sourcePosition = i / ratio
            val center = sourcePosition.toInt()
            var weighted = 0.0
            var weightSum = 0.0
            for (tap in -HALF_TAPS + 1..HALF_TAPS) {
                val index = center + tap
                if (index !in input.indices) continue
                val x = sourcePosition - index
                val sinc = if (abs(x) < 1e-9) {
                    1.0
                } else {
                    sin(PI * cutoff * x) / (PI * cutoff * x)
                }
                val window = 0.5 + 0.5 * cos(PI * x / HALF_TAPS)
                val weight = sinc * window
                weighted += input[index] * weight
                weightSum += weight
            }
            out[i] = if (weightSum != 0.0) (weighted / weightSum).toFloat() else 0f
        }
        return out
    }
}

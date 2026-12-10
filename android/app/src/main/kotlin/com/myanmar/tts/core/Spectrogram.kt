package com.myanmar.tts.core

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sqrt

/** Linear-magnitude STFT matching OpenVoice's `spectrogram_torch` settings. */
object Spectrogram {

    const val N_FFT = 1024
    const val HOP = 256
    const val PAD = 384
    const val BINS = N_FFT / 2 + 1

    private val fft = Fft(N_FFT)
    private val window = FloatArray(N_FFT) {
        (0.5 - 0.5 * cos(2.0 * PI * it / N_FFT)).toFloat()
    }

    class Result(val data: FloatArray, val frames: Int) {
        /** Frequency-major copy: `[513][frames]`, used by the tone converter. */
        fun frequencyMajor(): FloatArray {
            val out = FloatArray(BINS * frames)
            for (f in 0 until frames) {
                for (b in 0 until BINS) out[b * frames + f] = data[f * BINS + b]
            }
            return out
        }
    }

    fun compute(audio: FloatArray): Result {
        require(audio.size > PAD) { "reference is too short" }

        val padded = FloatArray(audio.size + 2 * PAD)
        for (i in 0 until PAD) padded[i] = audio[PAD - i]
        System.arraycopy(audio, 0, padded, PAD, audio.size)
        for (i in 0 until PAD) padded[PAD + audio.size + i] = audio[audio.size - 2 - i]

        val frames = 1 + (padded.size - N_FFT) / HOP
        val data = FloatArray(frames * BINS)
        val re = FloatArray(N_FFT)
        val im = FloatArray(N_FFT)

        for (f in 0 until frames) {
            val offset = f * HOP
            for (i in 0 until N_FFT) {
                re[i] = padded[offset + i] * window[i]
                im[i] = 0f
            }
            fft.transform(re, im)
            val base = f * BINS
            for (b in 0 until BINS) {
                data[base + b] = sqrt(re[b] * re[b] + im[b] * im[b] + 1e-6f)
            }
        }
        return Result(data, frames)
    }
}

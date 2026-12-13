package com.myanmar.tts.zero_recap.asr

import org.jtransforms.fft.FloatFFT_1D
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.cos
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min

/** Whisper's 80-bin log-mel front end (30 s, 16 kHz, n_fft 400, hop 160). */
class WhisperMel(melFile: File) {

    companion object {
        const val SAMPLE_RATE = 16_000
        const val N_FFT = 400
        const val HOP = 160
        const val N_MELS = 80
        const val CHUNK_SAMPLES = 480_000
        const val FRAMES = 3_000
    }

    private val fft = FloatFFT_1D(N_FFT.toLong())
    private val window = FloatArray(N_FFT) { index ->
        (0.5 - 0.5 * cos(2.0 * Math.PI * index / N_FFT)).toFloat()
    }
    private val filters: FloatArray = run {
        val bytes = melFile.readBytes()
        require(bytes.size == N_MELS * 201 * 4) { "mel80.bin has the wrong size" }
        val floats = FloatArray(N_MELS * 201)
        ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer().get(floats)
        floats
    }

    fun features(samples: FloatArray): FloatArray {
        val audio = FloatArray(CHUNK_SAMPLES)
        System.arraycopy(samples, 0, audio, 0, min(samples.size, CHUNK_SAMPLES))
        val padded = FloatArray(CHUNK_SAMPLES + N_FFT)
        for (index in 0 until N_FFT / 2) {
            padded[index] = audio[N_FFT / 2 - index]
        }
        System.arraycopy(audio, 0, padded, N_FFT / 2, CHUNK_SAMPLES)
        for (index in 0 until N_FFT / 2) {
            padded[N_FFT / 2 + CHUNK_SAMPLES + index] =
                audio[CHUNK_SAMPLES - 2 - index]
        }

        val out = FloatArray(N_MELS * FRAMES)
        val frame = FloatArray(N_FFT)
        val power = FloatArray(N_FFT / 2 + 1)
        for (f in 0 until FRAMES) {
            val start = f * HOP
            for (index in 0 until N_FFT) {
                frame[index] = padded[start + index] * window[index]
            }
            fft.realForward(frame)
            power[0] = frame[0] * frame[0]
            power[N_FFT / 2] = frame[1] * frame[1]
            for (k in 1 until N_FFT / 2) {
                val re = frame[2 * k]
                val im = frame[2 * k + 1]
                power[k] = re * re + im * im
            }
            for (m in 0 until N_MELS) {
                var sum = 0.0
                val base = m * 201
                for (b in 0..200) {
                    sum += filters[base + b] * power[b]
                }
                out[m * FRAMES + f] = log10(max(sum, 1e-10)).toFloat()
            }
        }

        var peak = -Float.MAX_VALUE
        for (value in out) if (value > peak) peak = value
        val floor = peak - 8f
        for (index in out.indices) {
            out[index] = (max(out[index], floor) + 4f) / 4f
        }
        return out
    }
}

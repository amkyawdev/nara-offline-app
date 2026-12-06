package com.myanmar.tts.audio

import com.naman14.androidlame.AndroidLame
import com.naman14.androidlame.LameBuilder
import java.io.Closeable
import java.io.File

/**
 * Converts the model's 24 kHz mono PCM into an MP3 with LAME.
 *
 * The encoder is the pure C LAME build shipped in the AndroidLame AAR, so the
 * app stays offline and no codec is negotiated with the platform. The mono
 * entry point is used because the interleaved API distorted mono audio.
 */
object AudioConverter {

    /** Samples handed to LAME per call; the mp3 buffer must hold every one. */
    const val BLOCK = 8192

    fun floatToPcm16(
        samples: FloatArray,
        offset: Int = 0,
        count: Int = samples.size - offset
    ): ShortArray {
        val pcm = ShortArray(count)
        for (index in 0 until count) {
            val value = samples[offset + index].coerceIn(-1f, 1f)
            pcm[index] = (value * if (value < 0f) 32768f else 32767f).toInt().toShort()
        }
        return pcm
    }

    fun encodeMp3(
        samples: FloatArray,
        sampleRate: Int,
        file: File,
        bitrateKbps: Int = 128
    ) {
        if (samples.isEmpty()) throw IllegalArgumentException("No audio to encode")
        file.parentFile?.mkdirs()
        Mp3MonoStreamEncoder(sampleRate, file, bitrateKbps).use { encoder ->
            var offset = 0
            while (offset < samples.size) {
                val count = minOf(BLOCK, samples.size - offset)
                encoder.writePcm16(floatToPcm16(samples, offset, count), count)
                offset += count
            }
        }
    }

    /**
     * Streaming mono MP3 writer. Callers can feed silence and cue PCM in order,
     * which keeps long SRT timelines out of memory.
     */
    class Mp3MonoStreamEncoder(
        sampleRate: Int,
        file: File,
        bitrateKbps: Int = 128
    ) : Closeable {

        private val lame: AndroidLame = LameBuilder()
            .setInSampleRate(sampleRate)
            .setOutSampleRate(sampleRate)
            .setOutChannels(1)
            .setOutBitrate(bitrateKbps)
            .setMode(LameBuilder.Mode.MONO)
            .setQuality(2)
            .build()

        private val out = file.outputStream()
        private val buffer = ByteArray((1.25 * BLOCK).toInt() + 7200)
        private var closed = false

        fun writePcm16(pcm: ShortArray, count: Int = pcm.size) {
            if (closed) return
            var offset = 0
            while (offset < count) {
                val n = minOf(BLOCK, count - offset)
                val block = if (offset == 0 && n == pcm.size) pcm else pcm.copyOfRange(offset, offset + n)
                val encoded = lame.encode(block, block, n, buffer)
                if (encoded > 0) out.write(buffer, 0, encoded)
                offset += n
            }
        }

        fun writeSilence(samples: Int) {
            if (closed || samples <= 0) return
            val zeros = ShortArray(minOf(BLOCK, samples))
            var remaining = samples
            while (remaining > 0) {
                val n = minOf(remaining, zeros.size)
                val encoded = lame.encode(zeros, zeros, n, buffer)
                if (encoded > 0) out.write(buffer, 0, encoded)
                remaining -= n
            }
        }

        override fun close() {
            if (closed) return
            closed = true
            try {
                val tail = lame.flush(buffer)
                if (tail > 0) out.write(buffer, 0, tail)
                out.flush()
            } finally {
                runCatching { out.close() }
                runCatching { lame.close() }
            }
        }
    }
}

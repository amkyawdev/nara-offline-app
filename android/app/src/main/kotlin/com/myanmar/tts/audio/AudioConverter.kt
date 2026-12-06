package com.myanmar.tts.audio

import com.naman14.androidlame.AndroidLame
import com.naman14.androidlame.LameBuilder
import java.io.File

/**
 * Converts the model's 24 kHz mono `FloatArray` into an MP3 with LAME.
 *
 * The encoder is the pure C LAME build shipped in the AndroidLame AAR, so the
 * app stays offline and no codec is negotiated with the platform.
 */
object AudioConverter {

    /** Samples handed to LAME per call; the mp3 buffer must hold every one. */
    private const val BLOCK = 8192

    fun encodeMp3(
        samples: FloatArray,
        sampleRate: Int,
        file: File,
        bitrateKbps: Int = 128
    ) {
        if (samples.isEmpty()) throw IllegalArgumentException("No audio to encode")

        // Keep the model's native 24 kHz rate so the MP3 is not resampled.
        // Resampling changes the perceived voice and was a source of mismatch.
        // No ID3 tags: the LAME wrapper writes malformed UTF tags on some
        // devices; the filename already identifies the voice.
        val lame: AndroidLame = LameBuilder()
            .setInSampleRate(sampleRate)
            .setOutSampleRate(sampleRate)
            .setOutChannels(1)
            .setOutBitrate(bitrateKbps)
            .setMode(LameBuilder.Mode.MONO)
            .setQuality(2)
            .build()

        file.parentFile?.mkdirs()
        val buffer = ByteArray((1.25 * BLOCK).toInt() + 7200)

        try {
            file.outputStream().use { out ->
                var offset = 0
                while (offset < samples.size) {
                    val count = minOf(BLOCK, samples.size - offset)
                    val pcm = ShortArray(count)
                    for (index in 0 until count) {
                        val value = samples[offset + index].coerceIn(-1f, 1f)
                        pcm[index] = (value * if (value < 0f) 32768f else 32767f)
                            .toInt()
                            .toShort()
                    }
                    // Use the mono entry point. encodeBufferInterLeaved expects
                    // interleaved stereo and distorted the mono signal (strong
                    // second harmonic). Passing the same mono buffer as L/R is
                    // the correct LAME call for num_channels = 1.
                    val encoded = lame.encode(pcm, pcm, count, buffer)
                    if (encoded > 0) out.write(buffer, 0, encoded)
                    offset += count
                }
                val tail = lame.flush(buffer)
                if (tail > 0) out.write(buffer, 0, tail)
                out.flush()
            }
        } finally {
            lame.close()
        }
    }
}

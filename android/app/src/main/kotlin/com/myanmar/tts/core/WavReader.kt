package com.myanmar.tts.core

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Minimal 16-bit PCM WAV reader for clone references. */
object WavReader {

    fun read(file: File): Pair<FloatArray, Int> {
        val bytes = file.readBytes()
        require(bytes.size > 44) { "not a WAV file" }
        var offset = 12
        var channels = 1
        var sampleRate = 24_000
        var bits = 16
        var format = 1
        var dataStart = -1
        var dataLength = 0
        while (offset + 8 <= bytes.size) {
            val id = String(bytes, offset, 4, Charsets.US_ASCII)
            val size = ByteBuffer.wrap(bytes, offset + 4, 4)
                .order(ByteOrder.LITTLE_ENDIAN)
                .int
            if (id == "fmt " && offset + 8 + 16 <= bytes.size) {
                val fmt = ByteBuffer.wrap(bytes, offset + 8, 16).order(ByteOrder.LITTLE_ENDIAN)
                format = fmt.short.toInt()
                channels = fmt.short.toInt()
                sampleRate = fmt.int
                fmt.int
                fmt.short
                bits = fmt.short.toInt()
            } else if (id == "data") {
                dataStart = offset + 8
                dataLength = minOf(size, bytes.size - dataStart)
                break
            }
            offset += 8 + size + (size and 1)
        }
        require(dataStart > 0) { "WAV has no data chunk" }
        require(format == 1 && bits == 16) { "reference must be 16-bit PCM WAV" }
        require(channels in 1..2) { "unsupported channel count" }
        val frames = dataLength / (2 * channels)
        val out = FloatArray(frames)
        val buffer = ByteBuffer.wrap(bytes, dataStart, dataLength).order(ByteOrder.LITTLE_ENDIAN)
        for (frame in 0 until frames) {
            var sum = 0f
            for (channel in 0 until channels) {
                sum += buffer.short / 32768f
            }
            out[frame] = sum / channels
        }
        return out to sampleRate
    }
}

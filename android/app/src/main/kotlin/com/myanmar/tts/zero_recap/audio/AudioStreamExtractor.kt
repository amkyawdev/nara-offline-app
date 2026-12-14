package com.myanmar.tts.zero_recap.audio

import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import java.io.File
import java.nio.ByteBuffer

/**
 * Demuxes the first audio track and copies its encoded samples into an MP4/M4A.
 *
 * Nothing is decoded or re-encoded: MediaExtractor reads the compressed
 * samples and MediaMuxer writes them back, so a long movie is limited by disk
 * I/O rather than codec speed.
 */
class AudioStreamExtractor(private val context: Context) {

    fun extract(videoUri: String, outputPath: String): Map<String, Any?> {
        val extractor = MediaExtractor()
        try {
            val uri = Uri.parse(videoUri)
            if (uri.scheme == null || uri.scheme == "file") {
                extractor.setDataSource(uri.path ?: videoUri)
            } else {
                extractor.setDataSource(context, uri, null)
            }

            var trackIndex = -1
            var format: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val candidate = extractor.getTrackFormat(index)
                val mime = candidate.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    trackIndex = index
                    format = candidate
                    break
                }
            }
            require(trackIndex >= 0 && format != null) { "No audio track" }
            val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
            // MP4 can hold AAC and (API 29+) Opus; other codecs fall back to WAV.
            val muxable = mime == MediaFormat.MIMETYPE_AUDIO_AAC ||
                mime == MediaFormat.MIMETYPE_AUDIO_OPUS
            if (!muxable) throw IllegalStateException("Unsupported codec $mime")

            extractor.selectTrack(trackIndex)
            File(outputPath).parentFile?.mkdirs()
            val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val outTrack = muxer.addTrack(format)
            muxer.start()
            val buffer = ByteBuffer.allocateDirect(1 shl 20)
            val info = MediaCodec.BufferInfo()
            var samples = 0L
            try {
                while (true) {
                    val size = extractor.readSampleData(buffer, 0)
                    if (size < 0) break
                    info.set(0, size, extractor.sampleTime, extractor.sampleFlags)
                    muxer.writeSampleData(outTrack, buffer, info)
                    extractor.advance()
                    samples += 1
                }
            } finally {
                muxer.stop()
                muxer.release()
            }
            require(samples > 0) { "No audio samples" }
            return mapOf(
                "path" to outputPath,
                "mime" to "audio/mp4",
                "codec" to mime,
                "samples" to samples,
            )
        } finally {
            extractor.release()
        }
    }
}

package com.myanmar.tts.core

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import java.io.File

/**
 * Lossless recap export: cuts and concatenates the selected ranges by copying
 * the encoded samples through the NDK media muxer, so nothing is decoded or
 * re-encoded. Title, watermark, burned subtitles and narration are not applied;
 * those requests stay on [RecapRenderer].
 */
class StreamCopyRenderer(private val context: Context) {

    data class Segment(val startMs: Long, val endMs: Long)

    fun render(
        inputUri: String,
        outputPath: String,
        segments: List<Segment>,
        onProgress: (Int, String) -> Unit,
    ): Map<String, Any?> {
        val ranges = segments.filter { it.endMs > it.startMs }
        require(ranges.isNotEmpty()) { "no recap segments" }
        val output = File(outputPath)
        output.parentFile?.mkdirs()
        if (output.exists()) output.delete()

        val starts = ranges.map { it.startMs }.toLongArray()
        val ends = ranges.map { it.endMs }.toLongArray()
        val sink = ProgressSink(onProgress)
        val rotation = rotationOf(inputUri)
        val result: LongArray = if (inputUri.startsWith("content://")) {
            val pfd = context.contentResolver.openFileDescriptor(Uri.parse(inputUri), "r")
                ?: throw IllegalStateException("cannot open the input video")
            pfd.use { descriptor ->
                nativeCopyFd(descriptor.fd, outputPath, starts, ends, sink, rotation)
            } ?: throw IllegalStateException("stream copy returned no result")
        } else {
            nativeCopy(
                inputPath = inputUri.removePrefix("file://"),
                outputPath = outputPath,
                startsMs = starts,
                endsMs = ends,
                sink = sink,
                rotationDegrees = rotation,
            ) ?: throw IllegalStateException("stream copy returned no result")
        }
        if (!output.isFile) throw IllegalStateException("stream copy output missing")

        return mapOf(
            "path" to outputPath,
            "durationMs" to result[0],
            "width" to result[1].toInt(),
            "height" to result[2].toInt(),
            "videoSamples" to result[3],
            "audioSamples" to result[4],
            "mode" to "copy",
        )
    }

    private fun rotationOf(inputUri: String): Int {
        val retriever = MediaMetadataRetriever()
        return try {
            if (inputUri.startsWith("content://")) {
                retriever.setDataSource(context, Uri.parse(inputUri))
            } else {
                retriever.setDataSource(inputUri.removePrefix("file://"))
            }
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
                ?.toIntOrNull()
                ?: 0
        } catch (_: Exception) {
            0
        } finally {
            runCatching { retriever.release() }
        }
    }

    /** Receives the native progress percentages. */
    class ProgressSink(private val emit: (Int, String) -> Unit) {
        @Suppress("unused")
        fun onProgress(percent: Int) {
            emit(percent.coerceIn(0, 100), "Stream copy")
        }
    }

    private external fun nativeCopy(
        inputPath: String,
        outputPath: String,
        startsMs: LongArray,
        endsMs: LongArray,
        sink: ProgressSink,
        rotationDegrees: Int,
    ): LongArray?

    private external fun nativeCopyFd(
        inputFd: Int,
        outputPath: String,
        startsMs: LongArray,
        endsMs: LongArray,
        sink: ProgressSink,
        rotationDegrees: Int,
    ): LongArray?

    companion object {
        init {
            System.loadLibrary("nara_streamcopy")
        }
    }
}

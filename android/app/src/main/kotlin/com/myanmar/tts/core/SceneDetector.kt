package com.myanmar.tts.core

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import java.io.File
import java.io.FileOutputStream

/**
 * Lightweight on-device scene splitter.
 *
 * Samples keyframes, hashes an 8x8 grayscale thumbnail and marks a cut when the
 * hash distance rises above a threshold. Thumbnails for the scene cart are
 * written as JPEGs next to the app cache.
 */
class SceneDetector(private val context: Context) {

    fun detect(
        videoUri: String,
        thumbDir: String,
        maxScenes: Int = 24,
        threshold: Double = 0.32,
    ): List<Map<String, Any?>> {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, Uri.parse(videoUri))
            val durationMs = retriever
                .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: 0L
            if (durationMs <= 0L) return emptyList()

            val stepMs = maxOf(1000L, durationMs / 300L)
            var lastHash: IntArray? = null
            val cuts = mutableListOf<Pair<Long, Double>>()
            var time = stepMs
            while (time < durationMs - stepMs) {
                val bitmap = runCatching {
                    retriever.getFrameAtTime(
                        time * 1000,
                        MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                    )
                }.getOrNull()
                if (bitmap == null) {
                    time += stepMs
                    continue
                }
                val hash = averageHash(bitmap)
                bitmap.recycle()
                val previous = lastHash
                if (previous != null) {
                    val diff = distance(previous, hash)
                    if (diff >= threshold) cuts.add(time to diff)
                }
                lastHash = hash
                time += stepMs
            }

            val chosen = cuts
                .sortedByDescending { it.second }
                .take((maxScenes - 1).coerceAtLeast(1))
                .map { it.first }
                .sorted()
            val boundaries = mutableListOf(0L)
            boundaries.addAll(chosen)
            boundaries.add(durationMs)

            val folder = File(thumbDir).apply { mkdirs() }
            val scenes = mutableListOf<Map<String, Any?>>()
            for (index in 0 until boundaries.size - 1) {
                val start = boundaries[index]
                val end = boundaries[index + 1]
                if (end - start < 700L) continue
                val midpoint = (start + end) / 2
                val thumb = File(folder, "scene-$index.jpg")
                val score = cuts.firstOrNull { it.first == start }?.second ?: 0.0
                val frame = runCatching {
                    retriever.getFrameAtTime(
                        midpoint * 1000,
                        MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                    )
                }.getOrNull()
                if (frame != null) {
                    val height = (200.0 * frame.height / frame.width.coerceAtLeast(1))
                        .toInt()
                        .coerceAtLeast(1)
                    val scaled = Bitmap.createScaledBitmap(frame, 200, height, true)
                    runCatching {
                        FileOutputStream(thumb).use { output ->
                            scaled.compress(Bitmap.CompressFormat.JPEG, 78, output)
                        }
                    }
                    if (scaled !== frame) scaled.recycle()
                    frame.recycle()
                }
                scenes.add(
                    mapOf(
                        "startMs" to start,
                        "endMs" to end,
                        "score" to score,
                        "thumbPath" to if (thumb.exists()) thumb.absolutePath else "",
                    ),
                )
            }
            return scenes
        } finally {
            runCatching { retriever.release() }
        }
    }

    private fun averageHash(bitmap: Bitmap): IntArray {
        val small = Bitmap.createScaledBitmap(bitmap, 8, 8, true)
        val pixels = IntArray(64)
        small.getPixels(pixels, 0, 8, 0, 0, 8, 8)
        if (small !== bitmap) small.recycle()
        val gray = IntArray(64) { index ->
            val pixel = pixels[index]
            val red = (pixel shr 16) and 0xFF
            val green = (pixel shr 8) and 0xFF
            val blue = pixel and 0xFF
            (red * 299 + green * 587 + blue * 114) / 1000
        }
        val mean = gray.average()
        return IntArray(64) { if (gray[it] >= mean) 1 else 0 }
    }

    private fun distance(first: IntArray, second: IntArray): Double {
        var different = 0
        for (index in first.indices) {
            if (first[index] != second[index]) different++
        }
        return different / first.size.toDouble()
    }
}

package com.myanmar.tts.audio

import android.media.MediaPlayer
import java.io.File

/**
 * Plays a rendered WAV or MP3 file with pause, seek and position reporting.
 *
 * Streaming synthesis still uses [android.media.AudioTrack]; this player is for
 * finished files, where MediaPlayer gives seek and duration for free.
 * Every method is called from the platform thread (MethodChannel handlers).
 */
class AudioPlayer {

    private var player: MediaPlayer? = null
    private var finished = false

    var path: String? = null
        private set

    fun open(file: File): Map<String, Any?> {
        release()
        val created = MediaPlayer()
        created.setDataSource(file.absolutePath)
        created.setOnCompletionListener { finished = true }
        created.setOnErrorListener { _, _, _ ->
            finished = true
            true
        }
        created.prepare()
        created.start()

        player = created
        path = file.absolutePath
        finished = false
        return state()
    }

    fun pause(): Map<String, Any?> {
        val current = player ?: return state()
        if (current.isPlaying) runCatching { current.pause() }
        return state()
    }

    fun resume(): Map<String, Any?> {
        val current = player ?: return state()
        if (finished || current.currentPosition >= current.duration) {
            runCatching { current.seekTo(0) }
            finished = false
        }
        runCatching { current.start() }
        return state()
    }

    fun seek(positionMs: Int): Map<String, Any?> {
        val current = player ?: return state()
        val wasPlaying = current.isPlaying
        val target = positionMs.coerceIn(0, current.duration.coerceAtLeast(0))
        runCatching { current.seekTo(target) }
        if (wasPlaying) runCatching { current.start() }
        finished = false
        return state()
    }

    fun stop() {
        release()
    }

    fun state(): Map<String, Any?> {
        val current = player
        return mapOf(
            "path" to path,
            "positionMs" to (current?.let { runCatching { it.currentPosition }.getOrNull() } ?: 0),
            "durationMs" to (current?.let { runCatching { it.duration }.getOrNull() } ?: 0),
            "playing" to (current?.let { runCatching { it.isPlaying }.getOrDefault(false) } ?: false),
            "finished" to finished
        )
    }

    private fun release() {
        player?.let { current ->
            runCatching { current.stop() }
            runCatching { current.release() }
        }
        player = null
        path = null
        finished = false
    }
}

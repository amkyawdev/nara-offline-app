package com.myanmar.tts.audio

import android.content.Context
import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import java.io.File

/**
 * Plays a rendered WAV or MP3 file with Media3 ExoPlayer.
 *
 * ExoPlayer handles 24 kHz WAV/MP3 reliably and gives pause, seek and position
 * reporting without the MediaPlayer quirks that affected malformed ID3 tags.
 * Every method is called from the platform thread (MethodChannel handlers).
 */
class AudioPlayer(private val context: Context) {

    private var player: ExoPlayer? = null
    private var finished = false

    var path: String? = null
        private set

    fun open(file: File): Map<String, Any?> {
        release()
        val exo = ExoPlayer.Builder(context).build()
        exo.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(playbackState: Int) {
                if (playbackState == Player.STATE_ENDED) finished = true
            }
        })
        exo.setMediaItem(MediaItem.fromUri(Uri.fromFile(file)))
        exo.prepare()
        exo.playWhenReady = true
        player = exo
        path = file.absolutePath
        finished = false
        return state()
    }

    fun pause(): Map<String, Any?> {
        player?.pause()
        return state()
    }

    fun resume(): Map<String, Any?> {
        val current = player ?: return state()
        val duration = current.duration
        if (finished || (duration != C.TIME_UNSET && current.currentPosition >= duration)) {
            current.seekTo(0)
            finished = false
        }
        current.play()
        return state()
    }

    fun seek(positionMs: Int): Map<String, Any?> {
        val current = player ?: return state()
        current.seekTo(positionMs.coerceAtLeast(0).toLong())
        finished = false
        return state()
    }

    fun stop() {
        release()
    }

    fun state(): Map<String, Any?> {
        val current = player
        val duration = current?.duration?.takeIf { it != C.TIME_UNSET && it > 0 } ?: 0L
        return mapOf(
            "path" to path,
            "positionMs" to (current?.currentPosition?.coerceAtLeast(0) ?: 0L).toInt(),
            "durationMs" to duration.toInt(),
            "playing" to (current?.isPlaying ?: false),
            "finished" to finished,
        )
    }

    private fun release() {
        player?.release()
        player = null
        path = null
        finished = false
    }
}

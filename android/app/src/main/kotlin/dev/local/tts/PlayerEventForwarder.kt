package dev.local.tts

import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player

/** Sends ExoPlayer state changes to Dart as events on `tts/player/events`. */
class PlayerEventForwarder(private val player: Player) : Player.Listener {
    override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
        val (token, index) = mediaItem?.let { PlayerHub.parseMediaId(it.mediaId) } ?: return
        PlayerHub.emit(mapOf("type" to "segmentStarted", "token" to token, "index" to index))
    }

    override fun onIsPlayingChanged(isPlaying: Boolean) = emitPlaying()

    override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) = emitPlaying()

    override fun onPlaybackStateChanged(playbackState: Int) {
        if (playbackState != Player.STATE_ENDED) return
        val (token, _) = player.currentMediaItem?.let { PlayerHub.parseMediaId(it.mediaId) } ?: return
        PlayerHub.emit(mapOf("type" to "ended", "token" to token))
    }

    override fun onPlayerError(error: PlaybackException) {
        PlayerHub.emit(mapOf("type" to "error", "message" to (error.message ?: error.errorCodeName)))
    }

    private fun emitPlaying() {
        PlayerHub.emit(
            mapOf("type" to "playing", "isPlaying" to player.isPlaying, "playWhenReady" to player.playWhenReady),
        )
    }
}

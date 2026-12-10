package dev.local.tts

import androidx.annotation.OptIn
import androidx.media3.common.ForwardingPlayer
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi

/**
 * The player the MediaSession exposes. Transport commands from the
 * notification, lock screen and earphones aren't applied here. They go to
 * the Dart PlaybackController, the single state machine, which then drives
 * the real ExoPlayer through [PlayerChannel].
 */
@OptIn(UnstableApi::class)
class DartControlledPlayer(player: Player) : ForwardingPlayer(player) {
    override fun play() = command("play")

    override fun pause() = command("pause")

    override fun setPlayWhenReady(playWhenReady: Boolean) = command(if (playWhenReady) "play" else "pause")

    override fun seekToNext() = command("next")

    override fun seekToNextMediaItem() = command("next")

    override fun seekToPrevious() = command("previous")

    override fun seekToPreviousMediaItem() = command("previous")

    override fun getAvailableCommands(): Player.Commands =
        super.getAvailableCommands().buildUpon()
            .addAll(
                Player.COMMAND_PLAY_PAUSE,
                Player.COMMAND_SEEK_TO_NEXT,
                Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM,
                Player.COMMAND_SEEK_TO_PREVIOUS,
                Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM,
            )
            .build()

    override fun isCommandAvailable(command: Int): Boolean = availableCommands.contains(command)

    private fun command(action: String) {
        PlayerHub.emit(mapOf("type" to "command", "action" to action))
    }
}

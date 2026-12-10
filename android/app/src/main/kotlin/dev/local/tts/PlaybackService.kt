package dev.local.tts

import android.app.PendingIntent
import android.content.Intent
import android.os.Bundle
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.CommandButton
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionResult
import com.google.common.collect.ImmutableList
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

/**
 * The foreground media service. It provides the notification, lock-screen
 * and earphone controls, plus a one-tap "Save marker" action.
 *
 * Audio coexistence: the player never requests audio focus
 * (`handleAudioFocus = false`), so other apps (for example Brave playing
 * music) keep playing untouched. Calls are detected by [CallMonitor] instead
 * of through focus loss.
 */
@OptIn(UnstableApi::class)
class PlaybackService : MediaSessionService() {
    private var session: MediaSession? = null
    private var callMonitor: CallMonitor? = null

    override fun onCreate() {
        super.onCreate()
        val exo = ExoPlayer.Builder(this)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_SPEECH)
                    .build(),
                /* handleAudioFocus = */ false,
            )
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_LOCAL)
            .build()
        exo.addListener(PlayerEventForwarder(exo))
        PlayerHub.player = exo

        val saveMarker = CommandButton.Builder(CommandButton.ICON_UNDEFINED)
            .setDisplayName(getString(R.string.action_save_marker))
            .setCustomIconResId(R.drawable.ic_marker)
            .setSessionCommand(SessionCommand(ACTION_SAVE_MARKER, Bundle.EMPTY))
            .build()

        session = MediaSession.Builder(this, DartControlledPlayer(exo))
            .setCallback(SessionCallback())
            .setMediaButtonPreferences(ImmutableList.of(saveMarker))
            .setSessionActivity(
                PendingIntent.getActivity(
                    this,
                    0,
                    Intent(this, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
            .build()

        callMonitor = CallMonitor(this) { active ->
            // Emit before pausing, so Dart sees the interruption first and can
            // remember that it was playing.
            PlayerHub.emit(mapOf("type" to "interruption", "active" to active))
            if (active) {
                PlayerHub.holding = false
                exo.pause()
            }
        }.also { it.start() }
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = session

    override fun onUpdateNotification(session: MediaSession, startInForegroundRequired: Boolean) {
        super.onUpdateNotification(session, startInForegroundRequired || PlayerHub.mustStayForeground())
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = session?.player
        if (player == null || (!player.playWhenReady && !PlayerHub.mustStayForeground())) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        callMonitor?.stop()
        callMonitor = null
        session?.run {
            player.release()
            release()
        }
        session = null
        PlayerHub.player = null
        PlayerHub.holding = false
        super.onDestroy()
    }

    private inner class SessionCallback : MediaSession.Callback {
        override fun onConnect(
            session: MediaSession,
            controller: MediaSession.ControllerInfo,
        ): MediaSession.ConnectionResult =
            MediaSession.ConnectionResult.AcceptedResultBuilder(session)
                .setAvailableSessionCommands(
                    MediaSession.ConnectionResult.DEFAULT_SESSION_COMMANDS.buildUpon()
                        .add(SessionCommand(ACTION_SAVE_MARKER, Bundle.EMPTY))
                        .build(),
                )
                .build()

        override fun onCustomCommand(
            session: MediaSession,
            controller: MediaSession.ControllerInfo,
            customCommand: SessionCommand,
            args: Bundle,
        ): ListenableFuture<SessionResult> {
            if (customCommand.customAction != ACTION_SAVE_MARKER) {
                return super.onCustomCommand(session, controller, customCommand, args)
            }
            PlayerHub.emit(mapOf("type" to "command", "action" to "saveMarker"))
            return Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
        }
    }

    companion object {
        const val ACTION_SAVE_MARKER = "dev.local.tts.SAVE_MARKER"
    }
}

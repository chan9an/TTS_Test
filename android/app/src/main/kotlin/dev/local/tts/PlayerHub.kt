package dev.local.tts

import android.os.Handler
import android.os.Looper
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import io.flutter.plugin.common.EventChannel

/** Shared state between [PlaybackService] and [PlayerChannel] (same process, main thread). */
object PlayerHub {
    const val EXTRA_IS_LAST = "dev.local.tts.IS_LAST"

    /** The real player. Dart commands go here directly, bypassing [DartControlledPlayer]. */
    var player: ExoPlayer? = null

    var events: EventChannel.EventSink? = null

    /** True while Dart is buffering the next segment with playback intended. */
    var holding = false

    private val main = Handler(Looper.getMainLooper())

    /** Posts in order on the main thread, so Dart sees events in the order they were sent. */
    fun emit(event: Map<String, Any?>) {
        main.post { events?.success(event) }
    }

    /**
     * True while a "buffering" gap is in progress: either Dart asked to hold,
     * or the playlist ran out before the document's final segment. In both
     * cases the foreground service must stay up, so playback can resume from
     * the background.
     */
    fun mustStayForeground(): Boolean {
        val p = player ?: return false
        if (holding) return true
        val isLast = p.currentMediaItem?.mediaMetadata?.extras?.getBoolean(EXTRA_IS_LAST) ?: true
        return p.playbackState == Player.STATE_ENDED && p.playWhenReady && !isLast
    }

    /** Media ids are "token/index". */
    fun parseMediaId(mediaId: String): Pair<Int, Int>? {
        val parts = mediaId.split('/')
        if (parts.size != 2) return null
        val token = parts[0].toIntOrNull() ?: return null
        val index = parts[1].toIntOrNull() ?: return null
        return token to index
    }
}

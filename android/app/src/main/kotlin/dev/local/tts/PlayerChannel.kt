package dev.local.tts

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Bundle
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackParameters
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** The `tts/player` methods and `tts/player/events` stream used by Dart's MediaSessionBridge. */
class PlayerChannel(private val context: Context) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    /** Holding a connected controller keeps [PlaybackService] bound and alive. */
    private var controller: ListenableFuture<MediaController>? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "tts/player").setMethodCallHandler(this)
        EventChannel(messenger, "tts/player/events").setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        PlayerHub.events = events
    }

    override fun onCancel(arguments: Any?) {
        PlayerHub.events = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "connect") return connect(result)
        val player = PlayerHub.player ?: return result.error("NOT_CONNECTED", "Call connect first", null)
        when (call.method) {
            "setSource" -> {
                PlayerHub.holding = false
                player.setMediaItem(mediaItem(call))
                player.prepare()
                player.playWhenReady = call.argument<Boolean>("play")!!
            }
            "enqueue" -> player.addMediaItem(mediaItem(call))
            "play" -> {
                PlayerHub.holding = false
                player.play()
            }
            "pause" -> {
                PlayerHub.holding = false
                player.pause()
            }
            "buffer" -> {
                // Set the hold before pausing: the pause triggers a
                // notification update, which must already see the hold.
                PlayerHub.holding = true
                player.pause()
            }
            "stop" -> {
                PlayerHub.holding = false
                player.stop()
                player.clearMediaItems()
            }
            "setSpeed" -> player.playbackParameters =
                PlaybackParameters(call.argument<Double>("speed")!!.toFloat(), /* pitch = */ 1f)
            "setVolume" -> player.volume = call.argument<Double>("volume")!!.toFloat()
            "position" -> return result.success(player.currentPosition)
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    private fun connect(result: MethodChannel.Result) {
        val existing = controller
        val stale = existing != null && existing.isDone &&
            runCatching { !existing.get().isConnected }.getOrDefault(true)
        val future = if (existing == null || stale) {
            MediaController.Builder(context, SessionToken(context, ComponentName(context, PlaybackService::class.java)))
                .buildAsync()
                .also { controller = it }
        } else {
            existing
        }
        future.addListener({
            try {
                future.get()
                result.success(null)
            } catch (e: Exception) {
                controller = null
                result.error("CONNECT_FAILED", e.message, null)
            }
        }, ContextCompat.getMainExecutor(context))
    }

    private fun mediaItem(call: MethodCall): MediaItem {
        val token = call.argument<Int>("token")!!
        val index = call.argument<Int>("index")!!
        val extras = Bundle().apply { putBoolean(PlayerHub.EXTRA_IS_LAST, call.argument<Boolean>("isLast")!!) }
        return MediaItem.Builder()
            .setMediaId("$token/$index")
            .setUri(Uri.fromFile(File(call.argument<String>("path")!!)))
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(call.argument<String>("title"))
                    .setArtist(call.argument<String>("subtitle"))
                    .setExtras(extras)
                    .build(),
            )
            .build()
    }
}

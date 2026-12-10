package dev.local.tts

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** The `tts/encoder` channel. Encodes on a background thread and replies on the main thread. */
class EncoderChannel : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "tts/encoder").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "encodeM4a") return result.notImplemented()
        val pcm = File(call.argument<String>("pcmPath")!!)
        val sampleRate = call.argument<Int>("sampleRate")!!
        val out = File(call.argument<String>("outPath")!!)
        worker.execute {
            try {
                M4aEncoder.encodePcm16Mono(pcm, sampleRate, out)
                main.post { result.success(null) }
            } catch (e: Exception) {
                main.post { result.error("ENCODE_FAILED", e.message, null) }
            }
        }
    }
}

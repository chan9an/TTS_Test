package dev.local.tts

import android.app.Application
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * Owns one FlutterEngine for the process lifetime. The Dart playback
 * controller keeps running for background and screen-off playback, even after
 * the activity is destroyed.
 */
class TtsApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        val engine = FlutterEngine(this)
        val messenger = engine.dartExecutor.binaryMessenger
        PlayerChannel(this).register(messenger)
        EncoderChannel().register(messenger)
        HapticChannel(this).register(messenger)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
    }

    companion object {
        const val ENGINE_ID = "main"
    }
}

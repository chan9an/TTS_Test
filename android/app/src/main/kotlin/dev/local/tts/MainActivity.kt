package dev.local.tts

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun getCachedEngineId(): String = TtsApplication.ENGINE_ID

    override fun shouldDestroyEngineWithHost(): Boolean = false
}

package dev.local.tts

import android.content.ContentResolver
import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The `tts/haptics` channel, backing Dart's HapticService.
 *
 * It uses `VibrationEffect.Composition` primitives where they're supported,
 * then predefined effects (API 29), then a short one-shot. It does nothing
 * when the system haptic-feedback setting is off.
 */
class HapticChannel(context: Context) : MethodChannel.MethodCallHandler {
    private val resolver: ContentResolver = context.contentResolver
    private val vibrator: Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            context.getSystemService(Vibrator::class.java)
        }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "tts/haptics").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val v = vibrator
        if (v != null && v.hasVibrator() && hapticsEnabled()) {
            when (call.method) {
                "lowTick" -> primitive(v, PRIMITIVE_LOW_TICK, API_LOW_TICK, PREDEFINED_TICK, 8)
                "click" -> primitive(v, PRIMITIVE_CLICK, API_CLICK, PREDEFINED_CLICK, 15)
                "thud" -> primitive(v, PRIMITIVE_THUD, API_THUD, PREDEFINED_HEAVY_CLICK, 35)
                "doublePulse" -> doublePulse(v)
                else -> return result.notImplemented()
            }
        }
        result.success(null)
    }

    private fun hapticsEnabled(): Boolean =
        Settings.System.getInt(resolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1) != 0

    private fun primitive(v: Vibrator, id: Int, minApi: Int, predefined: Int, oneShotMs: Long) {
        when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && Build.VERSION.SDK_INT >= minApi &&
                v.areAllPrimitivesSupported(id) ->
                v.vibrate(VibrationEffect.startComposition().addPrimitive(id).compose())
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ->
                v.vibrate(VibrationEffect.createPredefined(predefined))
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O ->
                v.vibrate(VibrationEffect.createOneShot(oneShotMs, VibrationEffect.DEFAULT_AMPLITUDE))
            else -> @Suppress("DEPRECATION") v.vibrate(oneShotMs)
        }
    }

    private fun doublePulse(v: Vibrator) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && v.areAllPrimitivesSupported(PRIMITIVE_CLICK)) {
            v.vibrate(
                VibrationEffect.startComposition()
                    .addPrimitive(PRIMITIVE_CLICK)
                    .addPrimitive(PRIMITIVE_CLICK, 1f, DOUBLE_PULSE_GAP_MS)
                    .compose(),
            )
        } else {
            val pattern = longArrayOf(0, 15, DOUBLE_PULSE_GAP_MS.toLong(), 15)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                v.vibrate(VibrationEffect.createWaveform(pattern, -1))
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(pattern, -1)
            }
        }
    }

    private companion object {
        // These mirror VibrationEffect.Composition and VibrationEffect constants,
        // with the API level each primitive was added in.
        const val PRIMITIVE_CLICK = VibrationEffect.Composition.PRIMITIVE_CLICK
        const val PRIMITIVE_THUD = VibrationEffect.Composition.PRIMITIVE_THUD
        const val PRIMITIVE_LOW_TICK = VibrationEffect.Composition.PRIMITIVE_LOW_TICK
        const val API_CLICK = Build.VERSION_CODES.R
        const val API_THUD = Build.VERSION_CODES.S
        const val API_LOW_TICK = Build.VERSION_CODES.S
        const val PREDEFINED_TICK = VibrationEffect.EFFECT_TICK
        const val PREDEFINED_CLICK = VibrationEffect.EFFECT_CLICK
        const val PREDEFINED_HEAVY_CLICK = VibrationEffect.EFFECT_HEAVY_CLICK
        const val DOUBLE_PULSE_GAP_MS = 60
    }
}

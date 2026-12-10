package dev.local.tts

import android.content.Context
import android.media.AudioManager
import android.os.Build
import android.telephony.PhoneStateListener
import android.telephony.TelephonyManager
import androidx.core.content.ContextCompat

/**
 * Detects phone and VoIP calls without audio focus, which this app
 * deliberately doesn't hold.
 * - API 31+: `AudioManager` mode changes (ringing, in call, in communication).
 *   This covers cellular and VoIP calls and needs no permission.
 * - Older APIs: the telephony call state (cellular calls only), which needs
 *   no permission for LISTEN_CALL_STATE before API 31.
 */
class CallMonitor(context: Context, private val onChange: (active: Boolean) -> Unit) {
    private val audioManager = context.getSystemService(AudioManager::class.java)
    private val telephony = context.getSystemService(TelephonyManager::class.java)
    private val executor = ContextCompat.getMainExecutor(context)
    private var active = false
    private var modeListener: AudioManager.OnModeChangedListener? = null

    @Suppress("DEPRECATION")
    private var phoneListener: PhoneStateListener? = null

    fun start() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val listener = AudioManager.OnModeChangedListener { mode -> report(mode != AudioManager.MODE_NORMAL) }
            audioManager.addOnModeChangedListener(executor, listener)
            modeListener = listener
        } else {
            @Suppress("DEPRECATION")
            val listener = object : PhoneStateListener() {
                @Deprecated("Deprecated in Java")
                override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                    report(state != TelephonyManager.CALL_STATE_IDLE)
                }
            }
            @Suppress("DEPRECATION")
            telephony.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
            phoneListener = listener
        }
    }

    fun stop() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            modeListener?.let { audioManager.removeOnModeChangedListener(it) }
        } else {
            @Suppress("DEPRECATION")
            phoneListener?.let { telephony.listen(it, PhoneStateListener.LISTEN_NONE) }
        }
        modeListener = null
        phoneListener = null
    }

    private fun report(nowActive: Boolean) {
        if (nowActive == active) return
        active = nowActive
        onChange(nowActive)
    }
}

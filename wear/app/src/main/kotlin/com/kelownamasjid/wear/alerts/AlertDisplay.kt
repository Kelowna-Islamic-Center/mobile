package com.kelownamasjid.wear.alerts

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import com.kelownamasjid.wear.ui.alert.AlertActivity

private const val WAKE_AFTER_MILLIS = 2_000L
private const val WAKE_MILLIS = 10_000L

/** Makes an alert visible on a sleeping watch, because many watches ignore the notification's full-screen intent. */
class AlertDisplay(private val context: Context) {
    private val handler = Handler(Looper.getMainLooper())
    private val power = context.getSystemService(PowerManager::class.java)

    private var wakeLock: PowerManager.WakeLock? = null

    fun show() {
        hide()
        openAlertScreen()
        // Later, because a full-screen intent only opens the alert screen while the display is off
        handler.postDelayed(::wake, WAKE_AFTER_MILLIS)
    }

    /** The display then turns off after the watch's usual time. */
    fun hide() {
        handler.removeCallbacksAndMessages(null)
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
    }

    /** Without TURN_SCREEN_ON some Android versions ignore this. */
    private fun wake() {
        if (power.isInteractive) return
        // Deprecated in favour of a flag for the app's own window, but here the notification must show
        @Suppress("DEPRECATION")
        val flags = PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP
        wakeLock = power.newWakeLock(flags, "${context.packageName}:alert-display").apply {
            setReferenceCounted(false)
            acquire(WAKE_MILLIS)
        }
    }

    /** Android lets apps with this permission open a screen from the background. It can only be given over adb. */
    @SuppressLint("WearRecents") // A service can't start a screen without this flag
    private fun openAlertScreen() {
        if (!Settings.canDrawOverlays(context)) return
        try {
            context.startActivity(Intent(context, AlertActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: RuntimeException) {
            Log.e("AlertDisplay", "Android refused to open the alert screen", e)
        }
    }
}

package com.kelownamasjid.wear.alerts

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator

private const val ROUND_MILLIS = 3_000L
private const val REMINDER_MILLIS = 2_000L
private const val PAUSE_MILLIS = 1_000L

/** Vibrates as an alarm. Otherwise Android suppresses it from the background, in battery saver or in do-not-disturb. */
class AlertVibration(context: Context) {
    private val vibrator = context.getSystemService(Vibrator::class.java)
    private val handler = Handler(Looper.getMainLooper())

    /** The athan vibrates until it is stopped, the reminder twice for a moment. */
    fun start(kind: AlertKind) {
        stop()
        when (kind) {
            AlertKind.ATHAN -> vibrateInRounds()
            AlertKind.REMINDER -> {
                vibrate(0, 300, 200, 300)
                handler.postDelayed(vibrator::cancel, REMINDER_MILLIS)
            }
        }
    }

    fun stop() {
        handler.removeCallbacksAndMessages(null)
        vibrator.cancel()
    }

    /** Not one long pattern: Android can end that when the screen turns off. This way it only loses a round. */
    private fun vibrateInRounds() {
        vibrate(0, 800, 400, 800)
        handler.postDelayed(::vibrateInRounds, ROUND_MILLIS)
    }

    /**
     * [timings]: off and on in turn, in milliseconds. Then a pause repeats until the next round or a cancel: on Android 11
     * our notification's own vibration, which can come later, would end this one if it didn't repeat.
     */
    private fun vibrate(vararg timings: Long) {
        val withPause = timings + PAUSE_MILLIS
        val strengths = IntArray(withPause.size) { if (it % 2 == 0) 0 else 255 }
        val effect = VibrationEffect.createWaveform(withPause, strengths, withPause.lastIndex)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(effect, ALARM_AUDIO)
        }
    }
}

/** Decides which volume applies, and lets an alarm through do-not-disturb. */
internal val ALARM_AUDIO: AudioAttributes = AudioAttributes.Builder()
    .setUsage(AudioAttributes.USAGE_ALARM)
    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
    .build()

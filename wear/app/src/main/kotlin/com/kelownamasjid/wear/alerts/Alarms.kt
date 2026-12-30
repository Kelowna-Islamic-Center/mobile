package com.kelownamasjid.wear.alerts

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import com.kelownamasjid.wear.ui.MainActivity
import java.time.Instant

/** Alarms without any data. Each has a number instead, and setting it again replaces it. */
class Alarms(private val context: Context) {
    private val alarmManager = context.getSystemService(AlarmManager::class.java)

    /** Replaces all alarms of the app. */
    fun set(alertTimes: List<Instant>, wakeTimes: List<Instant>) {
        val alerts = alertTimes.toSet()
        val times = (alerts + wakeTimes).sorted().take(MAX_ALARMS)
        val isExactAllowed = areExactAlarmsAllowed(context)
        if (!isExactAllowed) Log.w(TAG, "Exact alarms are not allowed, alerts can be late")

        times.forEachIndexed { number, time -> set(number, time, isAlert = time in alerts, isExactAllowed) }
        for (number in times.size until MAX_ALARMS) {
            pendingIntent(number, PendingIntent.FLAG_NO_CREATE)?.let {
                alarmManager.cancel(it)
                it.cancel()
            }
        }
    }

    private fun set(number: Int, time: Instant, isAlert: Boolean, isExactAllowed: Boolean) {
        val alarm = checkNotNull(pendingIntent(number, PendingIntent.FLAG_UPDATE_CURRENT))
        val millis = time.toEpochMilli()
        if (isExactAllowed) {
            try {
                if (isAlert) {
                    // The kind of alarm that battery saving delays least
                    alarmManager.setAlarmClock(AlarmManager.AlarmClockInfo(millis, showApp()), alarm)
                } else {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, millis, alarm)
                }
                return
            } catch (e: SecurityException) {
                // The permission can be taken away at any time
                Log.w(TAG, "The exact alarm was refused", e)
            }
        }
        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, millis, alarm)
    }

    private fun pendingIntent(number: Int, flag: Int): PendingIntent? {
        // Without the flag Android can deliver it later, behind other broadcasts
        val intent = Intent(context, AlarmReceiver::class.java).addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
        return PendingIntent.getBroadcast(context, number, intent, flag or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun showApp() =
        PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)

    private companion object {
        const val TAG = "Alarms"

        // 48 hours need about 25: 10 athans, 10 reminders, Jumuah and tests
        const val MAX_ALARMS = 50
    }
}

fun areExactAlarmsAllowed(context: Context): Boolean =
    Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
        context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

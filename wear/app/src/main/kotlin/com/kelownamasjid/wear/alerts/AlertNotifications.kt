package com.kelownamasjid.wear.alerts

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.alert.AlertActivity
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.inLanguage
import com.kelownamasjid.wear.ui.nameId
import java.time.Duration

class AlertNotifications(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)
    private val texts = context.inLanguage(context.appData.settings.current.language)

    init {
        // A channel can't be changed once it exists. This one had no vibration.
        manager.deleteNotificationChannel(OLD_CHANNEL)

        // The service vibrates and plays itself, as an alarm. But Wear OS shows a notification at once only
        // if it has a sound or a vibration, so this has one that is too short to feel.
        val alerts = NotificationChannel(CHANNEL, texts.getString(R.string.channel_alerts), NotificationManager.IMPORTANCE_HIGH)
        alerts.setSound(null, null)
        alerts.vibrationPattern = longArrayOf(0, 1)
        alerts.lockscreenVisibility = Notification.VISIBILITY_PUBLIC

        // For what must not turn the display on or show over the alert screen
        val quiet = NotificationChannel(
            QUIET_CHANNEL, texts.getString(R.string.channel_quiet), NotificationManager.IMPORTANCE_LOW,
        )
        quiet.setSound(null, null)
        quiet.enableVibration(false)

        val refused = NotificationChannel(
            REFUSED_CHANNEL, texts.getString(R.string.channel_refused), NotificationManager.IMPORTANCE_HIGH,
        )
        refused.setSound(null, null)
        refused.vibrationPattern = longArrayOf(0, 800, 400, 800, 400, 800)
        refused.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        manager.createNotificationChannels(listOf(alerts, quiet, refused))
    }

    /**
     * For the service. Some watches open the alert screen for it while the display is off, others only show it.
     * [isQuiet]: only in the list of notifications. [isRepeated]: it shows already and must not alert again.
     */
    fun running(running: RunningAlert, isQuiet: Boolean, isRepeated: Boolean): Notification {
        val alertScreen = activity(AlertActivity::class.java)
        val stop = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, StopReceiver::class.java).addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val isAthan = running.alert.kind == AlertKind.ATHAN
        return builder(if (isQuiet) QUIET_CHANNEL else CHANNEL, running)
            .setContentIntent(alertScreen)
            .apply { if (!isQuiet) setFullScreenIntent(alertScreen, true) }
            .addAction(0, texts.getString(if (isAthan) R.string.stop else R.string.ok), stop)
            .setDeleteIntent(stop)
            .setOnlyAlertOnce(isRepeated)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    /** Vibrates by itself, for when Android didn't let the service start. */
    fun showRefused(running: RunningAlert) =
        manager.notify(REFUSED_ID, builder(REFUSED_CHANNEL, running).setAutoCancel(true).build())

    /** Also for one that came during an athan. Stays quietly until it is dismissed or the athan comes. */
    fun showFinishedReminder(alert: Alert) {
        val left = Duration.between(context.appData.now(), alert.athanAt).toMillis()
        if (left <= 0) return
        val at = if (alert.prayer == PrayerId.JUMUAH) R.string.jumuah_at else R.string.athan_at
        val notification = NotificationCompat.Builder(context, QUIET_CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(texts.getString(alert.prayer.nameId))
            .setContentText(texts.getString(at, texts.formatTime(alert.athanAt)))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setContentIntent(activity(MainActivity::class.java))
            .setAutoCancel(true)
            .setSilent(true)
            .setTimeoutAfter(left)
            .build()
        manager.notify(FINISHED_REMINDER_ID, notification)
    }

    private fun builder(channel: String, running: RunningAlert): NotificationCompat.Builder {
        val (alert, minutesLeft) = running
        val prayer = texts.getString(alert.prayer.nameId)
        val builder = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_notification)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(activity(MainActivity::class.java))
        return when (alert.kind) {
            AlertKind.ATHAN -> builder
                .setContentTitle(texts.getString(R.string.prayer_and_time, prayer, texts.formatTime(alert.athanAt)))
                .setContentText(texts.getString(R.string.time_for_athan))
            AlertKind.REMINDER -> builder
                .setContentTitle(prayer)
                .setContentText(
                    texts.resources.getQuantityString(R.plurals.in_minutes, minutesLeft, minutesLeft.toString()),
                )
        }
    }

    private fun activity(activity: Class<*>): PendingIntent = PendingIntent.getActivity(
        context, 0, Intent(context, activity), PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        const val CHANNEL = "alerts_running"
        const val QUIET_CHANNEL = "alerts_finished"
        const val REFUSED_CHANNEL = "alerts_refused"

        /** The service uses this and the next one in turn. */
        const val FIRST_RUNNING_ID = 1
        const val REFUSED_ID = 3
        const val FINISHED_REMINDER_ID = 4

        private const val OLD_CHANNEL = "alerts"
    }
}

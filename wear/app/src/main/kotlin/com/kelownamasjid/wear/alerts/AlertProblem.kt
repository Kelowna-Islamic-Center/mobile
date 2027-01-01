package com.kelownamasjid.wear.alerts

import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.core.net.toUri

/** Something that Android doesn't allow the app, so that alerts are late or don't show. */
enum class AlertProblem(private val settingsAction: String) {
    NOTIFICATIONS(Settings.ACTION_APP_NOTIFICATION_SETTINGS),

    // The names of the actions, because the constants need a newer Android
    FULL_SCREEN("android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT"),
    EXACT_ALARMS("android.settings.REQUEST_SCHEDULE_EXACT_ALARM");

    /** Opens the setting for it, or else the app's settings. Watches don't have every page. */
    fun openSettings(activity: Context) {
        val app = "package:${activity.packageName}".toUri()
        val pages = listOf(
            Intent(settingsAction).putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                .apply { if (this@AlertProblem != NOTIFICATIONS) data = app },
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app),
        )
        for (page in pages) {
            try {
                activity.startActivity(page)
                return
            } catch (e: ActivityNotFoundException) {
                Log.w(TAG, "This watch has no such page", e)
            } catch (e: SecurityException) {
                Log.w(TAG, "This watch doesn't let apps open the page", e)
            }
        }
    }

    companion object {
        private const val TAG = "AlertProblem"

        fun find(context: Context): List<AlertProblem> {
            val manager = context.getSystemService(NotificationManager::class.java)
            val isChannelOff = manager.getNotificationChannel(AlertNotifications.CHANNEL)?.importance ==
                NotificationManager.IMPORTANCE_NONE
            val canOpenScreen = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
                manager.canUseFullScreenIntent() || Settings.canDrawOverlays(context)
            return listOfNotNull(
                NOTIFICATIONS.takeIf { !manager.areNotificationsEnabled() || isChannelOff },
                FULL_SCREEN.takeIf { !canOpenScreen },
                EXACT_ALARMS.takeIf { !areExactAlarmsAllowed(context) },
            )
        }
    }
}

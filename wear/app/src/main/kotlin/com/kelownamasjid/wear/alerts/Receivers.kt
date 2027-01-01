package com.kelownamasjid.wear.alerts

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.data.BackgroundUpdate

/** Every alarm of the app arrives here, see [Alarms]. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        context.alerts.onAlarm()
        (context.applicationContext as PrayerTimesApp).onPrayerMoment()
    }
}

/** Android drops alarms in a restart, an app update and some permission changes. The others change when they are due. */
class SystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        context.alerts.replan()
        // An app that started before the watch was unlocked couldn't do this yet
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) BackgroundUpdate.schedule(context)
        (context.applicationContext as PrayerTimesApp).onPrayerMoment()
    }
}

/** The Stop button of the notification, and swiping it away. */
class StopReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = AlertService.stop()
}

package com.kelownamasjid.wear

import android.app.Application
import androidx.work.Configuration
import com.kelownamasjid.wear.alerts.AlertScheduler
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.BackgroundUpdate

/**
 * Also starts before the watch is unlocked after a restart, so it may only use device-protected storage here.
 *
 * As the [Configuration.Provider], it lets WorkManager start on first use instead of with the app. The usual way is
 * skipped when the app starts before the watch is unlocked.
 */
class PrayerTimesApp : Application(), Configuration.Provider {
    lateinit var data: AppData
        private set
    lateinit var alerts: AlertScheduler
        private set

    override val workManagerConfiguration = Configuration.Builder().build()

    override fun onCreate() {
        super.onCreate()
        useData(AppData(this))
        // Plans nothing yet: an alarm may have started the app, and must find the plan with its alert
        alerts = AlertScheduler(this)
        BackgroundUpdate.schedule(this)
    }

    internal fun useData(new: AppData) {
        data = new
        new.onDataChanged {
            alerts.replan()
            // The calculation method may have changed
            BackgroundUpdate.requestNow(this)
        }
    }

    /**
     * Runs at every athan, reminder and prayer, even if all alerts are off, and after a restart, an app update or
     * a change of the clock. The place to refresh whatever shows the past or next prayer without an open screen.
     */
    fun onPrayerMoment() {
        // Every day needs new times
        BackgroundUpdate.requestNow(this)
    }
}

package com.kelownamasjid.wear

import android.app.Application
import androidx.work.Configuration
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
        internal set

    override val workManagerConfiguration = Configuration.Builder().build()

    override fun onCreate() {
        super.onCreate()
        data = AppData(this)
        // The calculation method may have changed
        data.onDataChanged { BackgroundUpdate.requestNow(this) }
        BackgroundUpdate.schedule(this)
    }
}

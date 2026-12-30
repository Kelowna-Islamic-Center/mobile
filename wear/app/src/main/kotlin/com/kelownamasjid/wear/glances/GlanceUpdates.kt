package com.kelownamasjid.wear.glances

import android.content.ComponentName
import android.content.Context
import android.os.UserManager
import android.text.format.DateFormat
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.complication.AthanCountdownService
import com.kelownamasjid.wear.complication.NextAthanService
import com.kelownamasjid.wear.complication.PastAthanService
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.tile.NextPrayerTileService
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.inLanguage

/**
 * Asks the watch to fetch the tile and the complications again. They also change by themselves at every prayer,
 * but some watch faces only show what they got last, and the times they got end after 48 hours.
 */
class GlanceUpdates(private val context: Context) {
    private var requestedPrayers: Any? = null
    private var requestedAthans: Any? = null

    /** Does nothing if they would look the same, for example after a reminder or a change of the alert type. */
    @Synchronized
    fun requestIfChanged() {
        val data = context.appData
        val days = data.prayerTimes.days.value
        val timetable = Timetable(days)
        val now = data.now()
        val basis = listOf(
            days,
            context.inLanguage(data.settings.current.language).getString(R.string.next_prayer),
            DateFormat.is24HourFormat(context),
            // Once more after unlocking: the tile can't be fetched before, and a request during the restart may be lost
            context.getSystemService(UserManager::class.java).isUserUnlocked,
        )

        // The method decides whether the tile warns
        val prayers = basis + data.settings.current.calculationMethod + timetable.nextPrayer(now)
        if (prayers != requestedPrayers) {
            TileService.getUpdater(context).requestUpdate(NextPrayerTileService::class.java)
            requestedPrayers = prayers
        }
        val athans = basis + timetable.nextAthan(now)
        if (athans != requestedAthans) {
            for (service in COMPLICATIONS) {
                ComplicationDataSourceUpdateRequester.create(context, ComponentName(context, service)).requestUpdateAll()
            }
            requestedAthans = athans
        }
    }

    private companion object {
        val COMPLICATIONS = listOf(PastAthanService::class.java, NextAthanService::class.java, AthanCountdownService::class.java)
    }
}

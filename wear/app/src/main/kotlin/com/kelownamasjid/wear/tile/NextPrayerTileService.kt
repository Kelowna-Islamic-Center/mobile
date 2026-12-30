package com.kelownamasjid.wear.tile

import android.content.Context
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.wear.protolayout.LayoutElementBuilders.Layout
import androidx.wear.protolayout.LayoutElementBuilders.LayoutElement
import androidx.wear.protolayout.TimelineBuilders.TimeInterval
import androidx.wear.protolayout.TimelineBuilders.Timeline
import androidx.wear.protolayout.TimelineBuilders.TimelineEntry
import androidx.wear.tiles.RequestBuilders.TileRequest
import androidx.wear.tiles.TileBuilders.Tile
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.ListenableFuture
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.glances.nextPrayerEntries
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.inLanguage

/** The tile with the next prayer. */
class NextPrayerTileService : TileService() {
    override fun onTileRequest(requestParams: TileRequest): ListenableFuture<Tile> =
        CallbackToFutureAdapter.getFuture { result ->
            result.set(Tile.Builder().setTileTimeline(timeline()).build())
            "NextPrayerTile"
        }

    private fun timeline(): Timeline {
        val localized: Context = inLanguage(appData.settings.current.language)
        // Without a validity: shown when no other entry is valid, so without times and after the last one
        val timeline = Timeline.Builder().addTimelineEntry(entry(localized.openAppLayout()).build())
        for (it in Timetable(appData.prayerTimes.days.value).nextPrayerEntries(appData.now())) {
            val validity = TimeInterval.Builder()
                .setStartMillis(it.from.toEpochMilli())
                .setEndMillis(it.until.toEpochMilli())
                .build()
            timeline.addTimelineEntry(entry(localized.nextPrayerLayout(it.moment)).setValidity(validity).build())
        }
        return timeline.build()
    }

    private fun entry(content: LayoutElement) =
        TimelineEntry.Builder().setLayout(Layout.Builder().setRoot(content).build())
}

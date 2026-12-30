package com.kelownamasjid.wear.tile

import android.content.Context
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.wear.protolayout.LayoutElementBuilders.Layout
import androidx.wear.protolayout.LayoutElementBuilders.LayoutElement
import androidx.wear.protolayout.ProtoLayoutScope
import androidx.wear.protolayout.TimelineBuilders.TimeInterval
import androidx.wear.protolayout.TimelineBuilders.Timeline
import androidx.wear.protolayout.TimelineBuilders.TimelineEntry
import androidx.wear.protolayout.expression.DynamicBuilders.DynamicInstant
import androidx.wear.protolayout.expression.VersionBuilders.VersionInfo
import androidx.wear.tiles.RequestBuilders.TileRequest
import androidx.wear.tiles.TileBuilders.Tile
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.ListenableFuture
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.glances.nextPrayerEntriesOfDays
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.inLanguage
import com.kelownamasjid.wear.ui.main.MainState

/** The first version of the watch's tiles that can count by itself. */
private val COUNTDOWN_SINCE = VersionInfo.Builder().setMajor(1).setMinor(200).build()

/** The tile with the next prayer and the times of the day. */
class NextPrayerTileService : TileService() {
    override fun onTileRequest(requestParams: TileRequest): ListenableFuture<Tile> =
        CallbackToFutureAdapter.getFuture { result ->
            val hasCountdown = requestParams.deviceConfiguration.rendererSchemaVersion >= COUNTDOWN_SINCE
            val clock = if (hasCountdown) DynamicInstant.platformTimeWithSecondsPrecision() else null
            result.set(Tile.Builder().setTileTimeline(tileTimeline(requestParams.scope, appData, clock)).build())
            "NextPrayerTile"
        }
}

/** Without a [clock] there is no countdown. The [scope] collects the pictures. */
internal fun Context.tileTimeline(scope: ProtoLayoutScope, data: AppData, clock: DynamicInstant?): Timeline {
    val settings = data.settings.current
    val localized = inLanguage(settings.language)
    val timetable = Timetable(data.prayerTimes.days.value)
    // Without a validity: shown when no other entry is valid, so without times and after the last one
    val timeline = Timeline.Builder().addTimelineEntry(entry(localized.openAppLayout()).build())
    for (it in timetable.nextPrayerEntriesOfDays(data.now())) {
        val state = MainState(timetable, it.from)
        // The same as on the main screen
        val areTimesRight = state.timesFrom == null && data.prayerTimes.methodOf(state.date) == settings.calculationMethod
        val layout = localized.nextPrayerLayout(scope, it.moment, prayersOfDay(state.rows), areTimesRight, clock)
        val validity = TimeInterval.Builder()
            .setStartMillis(it.from.toEpochMilli())
            .setEndMillis(it.until.toEpochMilli())
            .build()
        timeline.addTimelineEntry(entry(layout).setValidity(validity).build())
    }
    return timeline.build()
}

private fun entry(content: LayoutElement) =
    TimelineEntry.Builder().setLayout(Layout.Builder().setRoot(content).build())

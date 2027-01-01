package com.kelownamasjid.wear.complication

import android.content.Context
import androidx.annotation.StringRes
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.datasource.ComplicationDataTimeline
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingTimelineComplicationDataSourceService
import androidx.wear.watchface.complications.datasource.TimeInterval
import androidx.wear.watchface.complications.datasource.TimelineEntry
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.glances.GlanceEntry
import com.kelownamasjid.wear.glances.nextAthanEntries
import com.kelownamasjid.wear.glances.pastAthanEntries
import com.kelownamasjid.wear.glances.steps
import com.kelownamasjid.wear.time.KelownaTime
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.inLanguage
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime

/** The latest athan at or before now. */
class PastAthanService : AthanComplicationService(R.string.past_athan, example(PrayerId.DUHR, "13:01")) {
    override fun Timetable.entries(now: Instant) = pastAthanEntries(now)
}

/** The first athan after now. */
class NextAthanService : AthanComplicationService(R.string.next_athan, example(PrayerId.ASR, "15:19")) {
    override fun Timetable.entries(now: Instant) = nextAthanEntries(now)
}

/** The time left to the next athan. The watch counts by itself, only the ring needs new data. */
class AthanCountdownService : AthanComplicationService(R.string.countdown_to_athan, example(PrayerId.ASR, "15:19")) {
    override fun Timetable.entries(now: Instant) = nextAthanEntries(now)

    override fun Context.timeline(type: ComplicationType, entry: GlanceEntry, isLater: Boolean): List<TimelineEntry> {
        val count = when {
            type != ComplicationType.RANGED_VALUE -> 1
            isLater -> LATER_RING_STEPS
            else -> RING_STEPS
        }
        return entry.steps(count).map {
            TimelineEntry(TimeInterval(it.from, it.until), countdownComplication(type, entry.moment, it.progress))
        }
    }

    override fun Context.preview(type: ComplicationType, example: PrayerMoment) = countdownPreview(type, example)

    private companion object {
        const val RING_STEPS = 20

        /** Every step takes 2 KB. The app sends new ones at every athan, so these only show if that fails. */
        const val LATER_RING_STEPS = 4
    }
}

/** A source of data for watch faces. They get the coming 48 hours at once and switch at the athan by themselves. */
abstract class AthanComplicationService(
    @param:StringRes private val label: Int,
    private val example: PrayerMoment,
) : SuspendingTimelineComplicationDataSourceService() {
    protected abstract fun Timetable.entries(now: Instant): List<GlanceEntry>

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationDataTimeline {
        val type = request.complicationType
        val context = localized()
        val now = appData.now()
        val entries = Timetable(appData.prayerTimes.days.value).entries(now)
        val placeholder = context.placeholderComplication(type, label)
        // Older watch faces only show the default. Those with timelines would fall back to it after the last entry
        // and show an old athan, so the placeholder has an entry of its own.
        val timeline = entries.flatMapIndexed { index, entry -> context.timeline(type, entry, isLater = index > 1) }
        val default = timeline.lastOrNull { it.validity.start <= now }?.complicationData ?: placeholder
        val afterwards = entries.lastOrNull()?.let {
            TimelineEntry(TimeInterval(it.until, it.until + LONG_TIME), placeholder)
        }
        return ComplicationDataTimeline(default, timeline + listOfNotNull(afterwards))
    }

    /** What to show during [entry]. [isLater] is for all but the first two. */
    protected open fun Context.timeline(type: ComplicationType, entry: GlanceEntry, isLater: Boolean): List<TimelineEntry> =
        listOf(TimelineEntry(TimeInterval(entry.from, entry.until), athanComplication(type, label, entry.moment)))

    override fun getPreviewData(type: ComplicationType): ComplicationData = localized().preview(type, example)

    protected open fun Context.preview(type: ComplicationType, example: PrayerMoment): ComplicationData =
        athanComplication(type, label, example)

    private fun localized(): Context = inLanguage(appData.settings.current.language)

    private companion object {
        val LONG_TIME: Duration = Duration.ofDays(3650)
    }
}

private fun example(prayer: PrayerId, time: String) =
    PrayerMoment(prayer, KelownaTime.toInstant(LocalDate.of(2026, 12, 30), LocalTime.parse(time)))

package com.kelownamasjid.wear.glances

import com.kelownamasjid.wear.time.KelownaTime
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.Timetable
import java.time.Duration
import java.time.Instant
import java.time.LocalTime

/** What the tile or a complication shows from [from] until just before [until]. */
data class GlanceEntry(val moment: PrayerMoment, val from: Instant, val until: Instant)

private val RANGE = Duration.ofHours(48)

/** The next prayer from now on, for at least 48 hours. Empty without saved times. */
fun Timetable.nextPrayerEntries(now: Instant): List<GlanceEntry> =
    entries(now, previous = ::previousPrayer, next = ::nextPrayer, shown = ::nextPrayer)

/** Like [nextPrayerEntries], but midnight starts a new entry too, because the times of the day change then. */
fun Timetable.nextPrayerEntriesOfDays(now: Instant): List<GlanceEntry> = nextPrayerEntries(now).flatMap {
    val midnight = KelownaTime.toInstant(KelownaTime.date(it.from).plusDays(1), LocalTime.MIDNIGHT)
    if (midnight < it.until) listOf(it.copy(until = midnight), it.copy(from = midnight)) else listOf(it)
}

fun Timetable.nextAthanEntries(now: Instant): List<GlanceEntry> =
    entries(now, previous = ::pastAthan, next = ::nextAthan, shown = ::nextAthan)

fun Timetable.pastAthanEntries(now: Instant): List<GlanceEntry> =
    entries(now, previous = ::pastAthan, next = ::nextAthan, shown = ::pastAthan)

/** The first entry starts at [previous] and not at [now], so that it still counts if the clock is set back a little. */
private fun entries(
    now: Instant,
    previous: (Instant) -> PrayerMoment?,
    next: (Instant) -> PrayerMoment?,
    shown: (Instant) -> PrayerMoment?,
): List<GlanceEntry> = buildList {
    var from = previous(now)?.at ?: now
    while (from < now + RANGE) {
        val until = next(from)?.at ?: break
        add(GlanceEntry(shown(from) ?: break, from, until))
        from = until
    }
}

/** [progress] is how much of the time of an entry is over at [from], from 0 to 1. */
data class GlanceStep(val progress: Float, val from: Instant, val until: Instant)

/** Divides the entry into [count] equal parts, for a ring that fills up. */
fun GlanceEntry.steps(count: Int): List<GlanceStep> {
    val step = Duration.between(from, until).dividedBy(count.toLong())
    fun start(index: Int) = if (index == count) until else from + step.multipliedBy(index.toLong())
    return List(count) { GlanceStep(it / count.toFloat(), start(it), start(it + 1)) }
}

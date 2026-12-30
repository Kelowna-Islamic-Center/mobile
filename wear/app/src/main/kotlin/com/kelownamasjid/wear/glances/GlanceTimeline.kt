package com.kelownamasjid.wear.glances

import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.Timetable
import java.time.Duration
import java.time.Instant

/** What the tile or a complication shows from [from] until just before [until]. */
data class GlanceEntry(val moment: PrayerMoment, val from: Instant, val until: Instant)

private val RANGE = Duration.ofHours(48)

/** The next prayer from now on, for at least 48 hours. Empty without saved times. */
fun Timetable.nextPrayerEntries(now: Instant): List<GlanceEntry> =
    entries(now, previous = ::previousPrayer, next = ::nextPrayer, shown = ::nextPrayer)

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

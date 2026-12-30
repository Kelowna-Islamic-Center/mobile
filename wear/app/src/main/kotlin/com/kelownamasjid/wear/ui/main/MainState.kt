package com.kelownamasjid.wear.ui.main

import com.kelownamasjid.wear.time.KelownaTime
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.Timetable
import java.time.Duration
import java.time.Instant
import java.time.LocalDate

enum class RowStatus { PAST, NEXT, LATER }

data class DayRow(val moment: PrayerMoment, val status: RowStatus)

/** What the main screen shows at [now]. */
class MainState(timetable: Timetable, private val now: Instant) {
    /** Null only if there are no saved times. */
    val next: PrayerMoment? = timetable.nextPrayer(now)

    /** How much of the time from the previous prayer to the next is over, from 0 to 1. */
    val progress: Float = progress(timetable.previousPrayer(now))

    /**
     * The date of the list. In summer Isha can be after midnight. Until then the list stays on the evening it belongs
     * to, so that the prayer of the countdown is in it, and not another Isha almost a day later.
     */
    val date: LocalDate = KelownaTime.date(now).let { today ->
        val yesterday = today.minusDays(1)
        if (next != null && next in timetable.listFor(yesterday)) yesterday else today
    }

    val rows: List<DayRow> = timetable.listFor(date).map {
        DayRow(
            it,
            when {
                it == next -> RowStatus.NEXT
                it.at <= now -> RowStatus.PAST
                else -> RowStatus.LATER
            },
        )
    }

    /** The date that the times really are for, if not for [date]. */
    val timesFrom: LocalDate? = timetable.dayFor(date)?.date?.takeIf { it != date }

    private fun progress(previous: PrayerMoment?): Float {
        if (next == null || previous == null) return 0f
        val whole = Duration.between(previous.at, next.at).toMillis()
        return Duration.between(previous.at, now).toMillis().toFloat() / whole
    }
}

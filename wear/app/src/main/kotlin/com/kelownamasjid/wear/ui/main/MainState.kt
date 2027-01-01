package com.kelownamasjid.wear.ui.main

import com.kelownamasjid.wear.data.IftarCountdown
import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.time.HijriDate
import com.kelownamasjid.wear.time.KelownaTime
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.RAMADAN
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.time.hijriDate
import java.time.Duration
import java.time.Instant
import java.time.LocalDate

enum class RowStatus { PAST, NEXT, LATER }

data class DayRow(val moment: PrayerMoment, val status: RowStatus)

/** What the main screen shows at [now]. */
class MainState(timetable: Timetable, private val now: Instant, settings: Settings = Settings()) {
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

    val hijri: HijriDate? = timetable.hijriDate(now, settings.hijriCorrection)

    /** The time of iftar, if the screen has to say how long it still takes. */
    val iftar: Instant? = timetable.iftar(now)?.takeIf {
        when (settings.iftarCountdown) {
            IftarCountdown.OFF -> false
            // In the daytime the Hijri date is that of the fast
            IftarCountdown.RAMADAN -> hijri?.month == RAMADAN
            IftarCountdown.ALWAYS -> true
        }
    }

    /** Whether the countdown to [next] is also the one to iftar. */
    val isIftarNext: Boolean = iftar != null && next?.at == iftar

    /** When the alerts come back, null if they aren't paused. */
    val pauseEnd: Instant? = settings.pauseEnd(now)

    private fun progress(previous: PrayerMoment?): Float {
        if (next == null || previous == null) return 0f
        val whole = Duration.between(previous.at, next.at).toMillis()
        return Duration.between(previous.at, now).toMillis().toFloat() / whole
    }
}

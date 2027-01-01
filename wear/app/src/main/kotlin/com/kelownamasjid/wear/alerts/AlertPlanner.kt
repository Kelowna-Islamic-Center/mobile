package com.kelownamasjid.wear.alerts

import com.kelownamasjid.wear.data.MINUTES_BEFORE_CHOICES
import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.time.KelownaTime
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.Timetable
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant

/** [wakeTimes] are all athans and prayers, whether or not they have an alert. */
data class Planned(val alerts: List<Alert>, val wakeTimes: List<Instant>)

object AlertPlanner {
    val RANGE: Duration = Duration.ofHours(48)

    private val LONGEST_LEAD = Duration.ofMinutes(MINUTES_BEFORE_CHOICES.max().toLong())

    /** Everything after [now], for the next 48 hours, in order. Without the alerts of a pause. */
    fun plan(timetable: Timetable, settings: Settings, now: Instant): Planned {
        val until = now + RANGE
        val pauseEnd = settings.pauseEnd(now)
        // The reminder for a prayer just after the range is still in it
        val untilPrayer = until + LONGEST_LEAD

        val athans = timetable.athansBetween(now, until)
            .filter { it.prayer in settings.athans }
            .map { it.alert(AlertKind.ATHAN, it.at) }
        val jumuahs = timetable.prayersBetween(now, untilPrayer).filter { it.prayer == PrayerId.JUMUAH }
        val reminders = (timetable.athansBetween(now, untilPrayer).filterNot { it.isFridaysDuhr() } + jumuahs)
            .filter { it.prayer in settings.reminders }
            .map { it.alert(AlertKind.REMINDER, it.at - Duration.ofMinutes(settings.minutesBefore(it.prayer).toLong())) }
        val moments = timetable.athansBetween(now, until) + timetable.prayersBetween(now, until)
        return Planned(
            alerts = (athans + reminders)
                .filter { it.trigger > now && it.trigger <= until && (pauseEnd == null || it.trigger >= pauseEnd) }
                .sortedBy { it.trigger },
            wakeTimes = moments.map { it.at }.distinct().sorted(),
        )
    }

    private fun PrayerMoment.isFridaysDuhr() =
        prayer == PrayerId.DUHR && KelownaTime.date(at).dayOfWeek == DayOfWeek.FRIDAY

    private fun PrayerMoment.alert(kind: AlertKind, trigger: Instant) = Alert(kind, prayer, at, trigger)
}

package com.kelownamasjid.wear.alerts

import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.Timetable
import java.time.Duration
import java.time.Instant

/** [wakeTimes] are all athans and prayers, whether or not they have an alert. */
data class Planned(val alerts: List<Alert>, val wakeTimes: List<Instant>)

object AlertPlanner {
    val RANGE: Duration = Duration.ofHours(48)

    /** Everything after [now], for the next 48 hours, in order. */
    fun plan(timetable: Timetable, settings: Settings, now: Instant): Planned {
        val until = now + RANGE
        val lead = Duration.ofMinutes(settings.minutesBefore.toLong())

        // The reminder for an athan just after the range is still in it
        val alerts = timetable.athansBetween(now, until + lead).flatMap { athan ->
            listOfNotNull(
                athan.alert(AlertKind.ATHAN, athan.at).takeIf { athan.prayer in settings.athans },
                athan.alert(AlertKind.REMINDER, athan.at - lead).takeIf { athan.prayer in settings.reminders },
            )
        }
        val moments = timetable.athansBetween(now, until) + timetable.prayersBetween(now, until)
        return Planned(
            alerts = alerts.filter { it.trigger > now && it.trigger <= until }.sortedBy { it.trigger },
            wakeTimes = moments.map { it.at }.distinct().sorted(),
        )
    }

    private fun PrayerMoment.alert(kind: AlertKind, trigger: Instant) = Alert(kind, prayer, at, trigger)
}

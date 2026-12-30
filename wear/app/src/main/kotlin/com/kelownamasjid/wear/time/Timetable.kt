package com.kelownamasjid.wear.time

import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.util.TreeMap

data class PrayerMoment(val prayer: PrayerId, val at: Instant)

/** Answers which prayer comes when, from the saved [days]. Needs neither the current time nor a connection. */
class Timetable(days: Collection<DayTimes>) {
    private val savedDays = days.filter { it.times.isNotEmpty() }.associateByTo(TreeMap()) { it.date }

    /** The saved times to use for [date]. Another day's if that date isn't saved: the closest before it, else after it. */
    fun dayFor(date: LocalDate): DayTimes? = (savedDays.floorEntry(date) ?: savedDays.ceilingEntry(date))?.value

    /** The latest athan at or before [now]. */
    fun pastAthan(now: Instant): PrayerMoment? = athansBetween(now - SEARCH_RANGE, now).lastOrNull()

    /** The first athan after [now]. */
    fun nextAthan(now: Instant): PrayerMoment? = athansBetween(now, now + SEARCH_RANGE).firstOrNull()

    /** The athans after [after], up to and including [until]. */
    fun athansBetween(after: Instant, until: Instant): List<PrayerMoment> =
        momentsBetween(after, until) { day -> day.filter { it.prayer in ATHAN_PRAYERS } }

    /** Like [nextAthan], but on Fridays Jumuah at its own time replaces Duhr. */
    fun nextPrayer(now: Instant): PrayerMoment? = prayersBetween(now, now + SEARCH_RANGE).firstOrNull()

    /** The latest prayer at or before [now], from the same sequence as [nextPrayer]. */
    fun previousPrayer(now: Instant): PrayerMoment? = prayersBetween(now - SEARCH_RANGE, now).lastOrNull()

    /** The prayers after [after], up to and including [until], from the same sequence as [nextPrayer]. */
    fun prayersBetween(after: Instant, until: Instant): List<PrayerMoment> =
        momentsBetween(after, until) { day ->
            val replaced = if (day.any { it.prayer == PrayerId.JUMUAH }) PrayerId.DUHR else null
            day.filter { it.prayer != PrayerId.SHUROOQ && it.prayer != replaced }
        }

    /** Everything to show for [date], in order. Jumuah only on Fridays, an Isha after midnight last. */
    fun listFor(date: LocalDate): List<PrayerMoment> {
        val times = dayFor(date)?.times.orEmpty()
        return times
            .filterKeys { it != PrayerId.JUMUAH || date.dayOfWeek == DayOfWeek.FRIDAY }
            .map { (prayer, time) ->
                val isAfterMidnight = prayer == PrayerId.ISHA && time < (times[PrayerId.MAGHRIB] ?: LocalTime.NOON)
                PrayerMoment(prayer, KelownaTime.toInstant(if (isAfterMidnight) date.plusDays(1) else date, time))
            }
            .sortedBy { it.at }
    }

    /** Today's Maghrib from Fajr until Maghrib, else null. */
    fun iftar(now: Instant): Instant? {
        val today = listFor(KelownaTime.date(now))
        val fajr = today.find { it.prayer == PrayerId.FAJR }?.at ?: return null
        val maghrib = today.find { it.prayer == PrayerId.MAGHRIB }?.at ?: return null
        return maghrib.takeIf { now >= fajr && now < maghrib }
    }

    /** [select] picks what counts from the list of each day. */
    private fun momentsBetween(
        after: Instant,
        until: Instant,
        select: (List<PrayerMoment>) -> List<PrayerMoment>,
    ): List<PrayerMoment> {
        // Isha of the day before can be after midnight
        val firstDate = KelownaTime.date(after).minusDays(1)
        val lastDate = KelownaTime.date(until)
        return generateSequence(firstDate) { it.plusDays(1) }
            .takeWhile { it <= lastDate }
            .flatMap { select(listFor(it)) }
            .filter { it.at > after && it.at <= until }
            .sortedBy { it.at }
            .toList()
    }

    private companion object {
        // More than a day, so that a missing time leads to the prayer before or after it
        val SEARCH_RANGE: Duration = Duration.ofDays(2)
    }
}

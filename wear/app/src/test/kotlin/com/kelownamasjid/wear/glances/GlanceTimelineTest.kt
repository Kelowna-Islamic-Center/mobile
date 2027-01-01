package com.kelownamasjid.wear.glances

import com.kelownamasjid.wear.alerts.DEC_30
import com.kelownamasjid.wear.alerts.WINTER_TIMES
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.day
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerId.ASR
import com.kelownamasjid.wear.time.PrayerId.DUHR
import com.kelownamasjid.wear.time.PrayerId.FAJR
import com.kelownamasjid.wear.time.PrayerId.ISHA
import com.kelownamasjid.wear.time.PrayerId.JUMUAH
import com.kelownamasjid.wear.time.PrayerId.MAGHRIB
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.Timetable
import java.time.Duration
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class GlanceTimelineTest {
    private val winter = Timetable(listOf(day(DEC_30), day(DEC_30.plusDays(1))))

    private fun List<GlanceEntry>.shownAt(time: Instant): PrayerMoment? =
        filter { it.from <= time && time < it.until }.also { assertTrue("overlap at $time", it.size <= 1) }.singleOrNull()?.moment

    private fun moment(prayer: PrayerId, time: String) = PrayerMoment(prayer, at(time))

    /** Checks each timeline against the plain question of what is past or next, second by second around each change. */
    private fun assertRight(timetable: Timetable, now: Instant) {
        for ((entries, expected) in listOf<Pair<List<GlanceEntry>, (Instant) -> PrayerMoment?>>(
            timetable.nextPrayerEntries(now) to timetable::nextPrayer,
            timetable.nextAthanEntries(now) to timetable::nextAthan,
            timetable.pastAthanEntries(now) to timetable::pastAthan,
        )) {
            assertTrue("starts now", entries.first().from <= now)
            assertTrue("lasts 48 hours", entries.last().until >= now + Duration.ofHours(48))
            entries.zipWithNext { one, next -> assertEquals("no gap or overlap", one.until, next.from) }
            val changes = entries.map { it.until }.dropLast(1)
            for (time in listOf(now) + changes.flatMap { listOf(it.minusSeconds(1), it, it.plusSeconds(1)) }) {
                assertEquals("at $time", expected(time), entries.shownAt(time))
            }
        }
    }

    @Test
    fun `changes exactly at the athan`() {
        val past = winter.pastAthanEntries(at("15:00"))
        val next = winter.nextAthanEntries(at("15:00"))
        for ((time, expected) in mapOf(
            "15:18:59" to (DUHR to ASR), "15:19:00" to (ASR to MAGHRIB), "15:19:01" to (ASR to MAGHRIB),
        )) {
            assertEquals(time, expected, past.shownAt(at(time))?.prayer to next.shownAt(at(time))?.prayer)
        }
    }

    @Test
    fun `is right at any time of the day`() {
        for (time in listOf("00:00", "05:00", "06:57", "08:55", "12:00", "13:01", "15:18:59", "17:05", "23:59:59")) {
            assertRight(winter, at(time))
        }
    }

    @Test
    fun `before Fajr the past athan is yesterday's Isha, and after Isha the next is tomorrow's Fajr`() {
        val today = winter.pastAthanEntries(at("05:00"))
        assertEquals(moment(ISHA, "2026-12-29T18:44"), today.shownAt(at("05:00")))
        assertEquals(moment(FAJR, "06:57"), today.shownAt(at("06:57")))
        val evening = winter.nextAthanEntries(at("20:00"))
        for (time in listOf("20:00", "23:59:59", "2026-12-31T00:00")) {
            assertEquals(moment(FAJR, "2026-12-31T06:57"), evening.shownAt(at(time)))
        }
    }

    @Test
    fun `on Fridays the next prayer is Jumuah, but the athan is Duhr`() {
        val thursday = at("2026-12-31T20:00")
        val prayers = winter.nextPrayerEntries(thursday)
        assertEquals(moment(JUMUAH, "2027-01-01T13:30"), prayers.shownAt(at("2027-01-01T13:01")))
        assertEquals(moment(ASR, "2027-01-01T15:19"), prayers.shownAt(at("2027-01-01T13:30")))
        assertEquals(moment(DUHR, "2027-01-02T13:01"), prayers.shownAt(at("2027-01-02T12:00")))

        assertEquals(moment(DUHR, "2027-01-01T13:01"), winter.nextAthanEntries(thursday).shownAt(at("2027-01-01T12:00")))
        assertEquals(moment(DUHR, "2027-01-01T13:01"), winter.pastAthanEntries(thursday).shownAt(at("2027-01-01T13:30")))
        for (time in listOf("2027-01-01T13:00:59", "2027-01-01T13:01", "2027-01-01T13:15", "2027-01-01T13:30")) {
            assertRight(winter, at(time))
        }
    }

    @Test
    fun `an Isha after midnight comes before the next Fajr`() {
        val summer = Timetable(listOf(day(DEC_30, WINTER_TIMES + mapOf(FAJR to "03:10", MAGHRIB to "21:20", ISHA to "00:10"))))
        val next = summer.nextAthanEntries(at("22:00"))
        assertEquals(moment(ISHA, "2026-12-31T00:10"), next.shownAt(at("2026-12-31T00:09:59")))
        assertEquals(moment(FAJR, "2026-12-31T03:10"), next.shownAt(at("2026-12-31T00:10")))
        for (time in listOf("00:00", "00:10", "00:11", "03:10", "22:00")) assertRight(summer, at(time))
    }

    @Test
    fun `the entries of days also change at midnight`() {
        val entries = winter.nextPrayerEntriesOfDays(at("20:00"))
        assertEquals(entries.map { it.until }.dropLast(1), entries.map { it.from }.drop(1))
        assertEquals(
            listOf("2026-12-31T00:00", "2027-01-01T00:00", "2027-01-02T00:00").map(::at),
            entries.map { it.from }.filter { it !in winter.nextPrayerEntries(at("20:00")).map { entry -> entry.from } },
        )
        for (time in listOf("23:59:59", "2026-12-31T00:00")) assertEquals(FAJR, entries.shownAt(at(time))?.prayer)
    }

    @Test
    fun `the ring starts empty at every athan and is almost full before the next, across midnight too`() {
        val night = winter.nextAthanEntries(at("23:00")).first()
        val steps = night.steps(20)
        assertEquals(at("18:44") to at("2026-12-31T06:57"), steps.first().from to steps.last().until)
        steps.zipWithNext { one, next -> assertEquals(one.until, next.from) }
        assertEquals(0f, steps.first().progress)
        assertEquals(0.95f, steps.last().progress)
        // 5 hours 16 minutes of 12 hours 13 minutes
        assertEquals(0.4f, steps.single { it.from <= at("2026-12-31T00:00") && at("2026-12-31T00:00") < it.until }.progress)
    }

    @Test
    fun `old times go on`() = assertRight(winter, at("2027-01-20T14:00"))

    @Test
    fun `a clock that is a little behind changes nothing`() {
        val entries = winter.nextAthanEntries(at("15:00"))
        assertEquals(ASR, entries.shownAt(at("14:30"))?.prayer)
    }

    @Test
    fun `without times there is nothing`() {
        val empty = Timetable(emptyList())
        assertTrue((empty.nextPrayerEntries(at("15:00")) + empty.nextAthanEntries(at("15:00")) + empty.pastAthanEntries(at("15:00"))).isEmpty())
    }
}

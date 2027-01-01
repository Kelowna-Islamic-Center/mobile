package com.kelownamasjid.wear.time

import com.kelownamasjid.wear.time.PrayerId.ASR
import com.kelownamasjid.wear.time.PrayerId.DUHR
import com.kelownamasjid.wear.time.PrayerId.FAJR
import com.kelownamasjid.wear.time.PrayerId.ISHA
import com.kelownamasjid.wear.time.PrayerId.JUMUAH
import com.kelownamasjid.wear.time.PrayerId.MAGHRIB
import com.kelownamasjid.wear.time.PrayerId.SHUROOQ
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneOffset
import java.util.Locale
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TimetableTest {
    // A Wednesday in winter, and the days after it. Fajr and Isha differ, to see which day a time is from.
    private val wednesday = winterDay("2026-12-30", fajr = "06:57", isha = "18:44")
    private val thursday = winterDay("2026-12-31", fajr = "06:58", isha = "18:45")
    private val friday = winterDay("2027-01-01", fajr = "06:59", isha = "18:46")
    private val saturday = winterDay("2027-01-02", fajr = "07:00", isha = "18:47")
    private val winter = Timetable(listOf(wednesday, thursday, friday, saturday))

    // Isha is after midnight
    private val summerTuesday = summerDay("2026-06-23", isha = "00:14")
    private val summerWednesday = summerDay("2026-06-24", isha = "00:16")
    private val summer = Timetable(listOf(summerTuesday, summerWednesday))

    private fun day(date: String, vararg times: Pair<PrayerId, String>) =
        DayTimes(LocalDate.parse(date), times.associate { (prayer, time) -> prayer to LocalTime.parse(time) })

    // The API lists Jumuah every day
    private fun winterDay(date: String, fajr: String, isha: String) = day(
        date, FAJR to fajr, SHUROOQ to "08:55", DUHR to "13:02", ASR to "15:20", MAGHRIB to "17:06", ISHA to isha,
        JUMUAH to "13:30",
    )

    private fun summerDay(date: String, isha: String) = day(
        date, FAJR to "02:50", SHUROOQ to "04:48", DUHR to "13:02", ASR to "17:20", MAGHRIB to "21:15", ISHA to isha,
        JUMUAH to "13:30",
    )

    private fun DayTimes.without(vararg prayers: PrayerId) = copy(times = times - prayers.toSet())

    // All dates here are after the change to UTC-7. Written out, so that a wrong zone can't hide in the expected values.
    private fun at(local: String): Instant = LocalDateTime.parse(local).toInstant(ZoneOffset.ofHours(-7))

    private fun moment(prayer: PrayerId, local: String) = PrayerMoment(prayer, at(local))

    private fun assertAthans(timetable: Timetable, now: String, past: PrayerMoment, next: PrayerMoment) {
        assertEquals("past athan at $now", past, timetable.pastAthan(at(now)))
        assertEquals("next athan at $now", next, timetable.nextAthan(at(now)))
    }

    private fun assertPrayers(timetable: Timetable, now: String, previous: PrayerMoment, next: PrayerMoment) {
        assertEquals("previous prayer at $now", previous, timetable.previousPrayer(at(now)))
        assertEquals("next prayer at $now", next, timetable.nextPrayer(at(now)))
    }

    @Test
    fun `between two prayers`() {
        val duhr = moment(DUHR, "2026-12-30T13:02")
        val asr = moment(ASR, "2026-12-30T15:20")
        assertAthans(winter, "2026-12-30T14:00", duhr, asr)
        assertPrayers(winter, "2026-12-30T14:00", duhr, asr)
    }

    @Test
    fun `an athan is past from its exact time on`() {
        val duhr = moment(DUHR, "2026-12-30T13:02")
        val asr = moment(ASR, "2026-12-30T15:20")
        val maghrib = moment(MAGHRIB, "2026-12-30T17:06")
        assertAthans(winter, "2026-12-30T15:19:59.999", duhr, asr)
        assertAthans(winter, "2026-12-30T15:20", asr, maghrib)
        assertPrayers(winter, "2026-12-30T15:19:59.999", duhr, asr)
        assertPrayers(winter, "2026-12-30T15:20", asr, maghrib)
    }

    @Test
    fun `from Isha over midnight until Fajr`() {
        val isha = moment(ISHA, "2026-12-30T18:44")
        val fajr = moment(FAJR, "2026-12-31T06:58")
        for (now in listOf(
            "2026-12-30T18:44", "2026-12-30T23:59:59", "2026-12-31T00:00", "2026-12-31T00:00:01", "2026-12-31T06:57:59",
        )) {
            assertAthans(winter, now, isha, fajr)
            assertPrayers(winter, now, isha, fajr)
        }
    }

    @Test
    fun `before Fajr without yesterday saved uses today's Isha for yesterday`() {
        assertAthans(
            Timetable(listOf(thursday)), "2026-12-31T05:00",
            moment(ISHA, "2026-12-30T18:45"), moment(FAJR, "2026-12-31T06:58"),
        )
    }

    @Test
    fun `after Isha without tomorrow saved uses today's Fajr for tomorrow`() {
        assertAthans(
            Timetable(listOf(wednesday)), "2026-12-30T20:00",
            moment(ISHA, "2026-12-30T18:44"), moment(FAJR, "2026-12-31T06:57"),
        )
    }

    @Test
    fun `Shurooq is neither an athan nor a next prayer`() {
        val fajr = moment(FAJR, "2026-12-30T06:57")
        val duhr = moment(DUHR, "2026-12-30T13:02")
        for (now in listOf("2026-12-30T08:00", "2026-12-30T08:55", "2026-12-30T10:00")) {
            assertAthans(winter, now, fajr, duhr)
            assertPrayers(winter, now, fajr, duhr)
        }
    }

    @Test
    fun `the Friday athan is Duhr at its own time`() {
        val fajr = moment(FAJR, "2027-01-01T06:59")
        val duhr = moment(DUHR, "2027-01-01T13:02")
        val asr = moment(ASR, "2027-01-01T15:20")
        assertAthans(winter, "2027-01-01T13:01", fajr, duhr)
        assertAthans(winter, "2027-01-01T13:02", duhr, asr)
        assertAthans(winter, "2027-01-01T13:30", duhr, asr)
    }

    @Test
    fun `the next prayer on Friday is Jumuah instead of Duhr`() {
        val fajr = moment(FAJR, "2027-01-01T06:59")
        val jumuah = moment(JUMUAH, "2027-01-01T13:30")
        val asr = moment(ASR, "2027-01-01T15:20")
        assertPrayers(winter, "2027-01-01T12:00", fajr, jumuah)
        assertPrayers(winter, "2027-01-01T13:15", fajr, jumuah)
        assertPrayers(winter, "2027-01-01T13:30", jumuah, asr)
        assertPrayers(winter, "2027-01-01T14:00", jumuah, asr)
    }

    @Test
    fun `a Friday without a Jumuah time uses Duhr`() {
        val timetable = Timetable(listOf(thursday, friday.without(JUMUAH), saturday))
        val duhr = moment(DUHR, "2027-01-01T13:02")
        assertPrayers(timetable, "2027-01-01T12:00", moment(FAJR, "2027-01-01T06:59"), duhr)
        assertPrayers(timetable, "2027-01-01T13:15", duhr, moment(ASR, "2027-01-01T15:20"))
        assertEquals(
            listOf(FAJR, SHUROOQ, DUHR, ASR, MAGHRIB, ISHA),
            timetable.listFor(friday.date).map { it.prayer },
        )
    }

    @Test
    fun `Friday starts and ends at midnight`() {
        assertEquals(
            listOf(DUHR to 31, ASR to 31, MAGHRIB to 31, ISHA to 31, FAJR to 1, JUMUAH to 1, ASR to 1, MAGHRIB to 1,
                ISHA to 1, FAJR to 2, DUHR to 2),
            winter.prayersBetween(at("2026-12-31T12:00"), at("2027-01-02T14:00"))
                .map { it.prayer to KelownaTime.date(it.at).dayOfMonth },
        )
        assertPrayers(
            winter, "2026-12-31T23:59:59", moment(ISHA, "2026-12-31T18:45"), moment(FAJR, "2027-01-01T06:59"),
        )
        assertPrayers(
            winter, "2027-01-02T00:00", moment(ISHA, "2027-01-01T18:46"), moment(FAJR, "2027-01-02T07:00"),
        )
    }

    @Test
    fun `Isha after midnight belongs to the evening before`() {
        val maghrib = moment(MAGHRIB, "2026-06-23T21:15")
        val isha = moment(ISHA, "2026-06-24T00:14")
        val fajr = moment(FAJR, "2026-06-24T02:50")
        for (now in listOf("2026-06-23T23:59", "2026-06-24T00:00", "2026-06-24T00:13:59")) {
            assertAthans(summer, now, maghrib, isha)
            assertPrayers(summer, now, maghrib, isha)
        }
        for (now in listOf("2026-06-24T00:14", "2026-06-24T00:30")) {
            assertAthans(summer, now, isha, fajr)
            assertPrayers(summer, now, isha, fajr)
        }
        // At 00:30 while Isha of that evening is even later
        assertAthans(
            Timetable(listOf(summerDay("2026-06-23", isha = "00:45"))), "2026-06-24T00:30",
            maghrib, moment(ISHA, "2026-06-24T00:45"),
        )
    }

    @Test
    fun `Isha after midnight is last in the list`() {
        assertEquals(
            listOf(
                moment(FAJR, "2026-06-23T02:50"), moment(SHUROOQ, "2026-06-23T04:48"), moment(DUHR, "2026-06-23T13:02"),
                moment(ASR, "2026-06-23T17:20"), moment(MAGHRIB, "2026-06-23T21:15"), moment(ISHA, "2026-06-24T00:14"),
            ),
            summer.listFor(summerTuesday.date),
        )
    }

    @Test
    fun `Isha after midnight is recognised without a Maghrib time`() {
        val timetable = Timetable(listOf(summerTuesday.without(MAGHRIB)))
        assertEquals(moment(ISHA, "2026-06-24T00:14"), timetable.listFor(summerTuesday.date).last())
    }

    @Test
    fun `the week when Isha moves past midnight has every Isha once`() {
        val timetable = Timetable(
            listOf(
                summerDay("2026-06-09", isha = "23:58"),
                summerDay("2026-06-10", isha = "00:00"),
                summerDay("2026-06-11", isha = "00:01"),
            ),
        )
        assertEquals(
            listOf(at("2026-06-09T23:58"), at("2026-06-11T00:00"), at("2026-06-12T00:01")),
            timetable.athansBetween(at("2026-06-09T12:00"), at("2026-06-12T12:00"))
                .filter { it.prayer == ISHA }.map { it.at },
        )
    }

    @Test
    fun `a Friday night Isha after midnight comes before Saturday's prayers`() {
        val timetable = Timetable(listOf(summerDay("2026-06-26", isha = "00:14")))
        assertEquals(
            listOf(
                moment(JUMUAH, "2026-06-26T13:30"), moment(ASR, "2026-06-26T17:20"), moment(MAGHRIB, "2026-06-26T21:15"),
                moment(ISHA, "2026-06-27T00:14"), moment(FAJR, "2026-06-27T02:50"), moment(DUHR, "2026-06-27T13:02"),
            ),
            timetable.prayersBetween(at("2026-06-26T12:00"), at("2026-06-27T13:02")),
        )
    }

    @Test
    fun `the list has Jumuah on Fridays only, by the date asked for`() {
        val everyDay = listOf(FAJR, SHUROOQ, DUHR, ASR, MAGHRIB, ISHA)
        assertEquals(everyDay, winter.listFor(thursday.date).map { it.prayer })
        assertEquals(
            listOf(FAJR, SHUROOQ, DUHR, JUMUAH, ASR, MAGHRIB, ISHA),
            winter.listFor(friday.date).map { it.prayer },
        )
        assertEquals(everyDay, winter.listFor(saturday.date).map { it.prayer })

        // Thursday's times used on a Friday, and Friday's on a Saturday
        assertEquals(
            moment(JUMUAH, "2027-01-01T13:30"),
            Timetable(listOf(thursday)).listFor(friday.date).single { it.prayer == JUMUAH },
        )
        assertEquals(everyDay, Timetable(listOf(friday)).listFor(saturday.date).map { it.prayer })
    }

    @Test
    fun `the list is in the order of the times`() {
        val earlyJumuah = Timetable(listOf(day("2027-01-01", JUMUAH to "12:45", DUHR to "13:02", FAJR to "06:59")))
        assertEquals(listOf(FAJR, JUMUAH, DUHR), earlyJumuah.listFor(friday.date).map { it.prayer })
    }

    @Test
    fun `old times are used at the same time of day`() {
        for (now in listOf("2026-12-31", "2027-01-01", "2027-01-29")) {
            val timetable = Timetable(listOf(wednesday))
            assertEquals(wednesday, timetable.dayFor(LocalDate.parse(now)))
            assertAthans(timetable, "${now}T14:00", moment(DUHR, "${now}T13:02"), moment(ASR, "${now}T15:20"))
        }
    }

    @Test
    fun `uses the date itself, else the closest day before, else the closest after`() {
        val timetable = Timetable(listOf(saturday, wednesday, thursday))
        assertEquals(thursday, timetable.dayFor(thursday.date))
        assertEquals(thursday, timetable.dayFor(friday.date))
        assertEquals(saturday, timetable.dayFor(saturday.date.plusDays(30)))
        assertEquals(wednesday, timetable.dayFor(wednesday.date.minusDays(3)))
    }

    @Test
    fun `only future days saved`() {
        assertAthans(
            Timetable(listOf(saturday, friday)), "2026-12-30T14:00",
            moment(DUHR, "2026-12-30T13:02"), moment(ASR, "2026-12-30T15:20"),
        )
    }

    @Test
    fun `a saved day without a single time doesn't hide the others`() {
        val timetable = Timetable(listOf(wednesday, DayTimes(thursday.date, emptyMap())))
        assertEquals(wednesday, timetable.dayFor(thursday.date))
    }

    @Test
    fun `nothing saved`() {
        val now = at("2026-12-30T14:00")
        for (timetable in listOf(Timetable(emptyList()), Timetable(listOf(DayTimes(wednesday.date, emptyMap()))))) {
            assertNull(timetable.dayFor(wednesday.date))
            assertNull(timetable.pastAthan(now))
            assertNull(timetable.nextAthan(now))
            assertNull(timetable.previousPrayer(now))
            assertNull(timetable.nextPrayer(now))
            assertEquals(emptyList<PrayerMoment>(), timetable.listFor(wednesday.date))
            assertEquals(emptyList<PrayerMoment>(), timetable.athansBetween(now, at("2027-01-05T00:00")))
        }
    }

    @Test
    fun `a missing time is skipped`() {
        val duhr = moment(DUHR, "2026-12-30T13:02")
        val maghrib = moment(MAGHRIB, "2026-12-30T17:06")
        val timetable = Timetable(listOf(wednesday.without(ASR), thursday))
        assertAthans(timetable, "2026-12-30T14:00", duhr, maghrib)
        assertAthans(timetable, "2026-12-30T16:00", duhr, maghrib)
        assertEquals(listOf(FAJR, SHUROOQ, DUHR, MAGHRIB, ISHA), timetable.listFor(wednesday.date).map { it.prayer })
    }

    @Test
    fun `a missing Isha or Fajr leads to the athan before or after it`() {
        val timetable = Timetable(listOf(wednesday.without(ISHA), thursday.without(FAJR)))
        assertAthans(timetable, "2026-12-31T00:30", moment(MAGHRIB, "2026-12-30T17:06"), moment(DUHR, "2026-12-31T13:02"))
    }

    @Test
    fun `a single usable time is enough`() {
        val timetable = Timetable(listOf(day("2026-06-23", ISHA to "00:14")))
        assertAthans(timetable, "2026-06-24T00:10", moment(ISHA, "2026-06-23T00:14"), moment(ISHA, "2026-06-24T00:14"))
        assertAthans(timetable, "2026-06-24T00:20", moment(ISHA, "2026-06-24T00:14"), moment(ISHA, "2026-06-25T00:14"))
    }

    @Test
    fun `the next athan can be a little more than a day away`() {
        val timetable = Timetable(listOf(day("2026-06-23", ISHA to "00:14"), day("2026-06-24", ISHA to "00:16")))
        assertAthans(timetable, "2026-06-24T00:14", moment(ISHA, "2026-06-24T00:14"), moment(ISHA, "2026-06-25T00:16"))
    }

    @Test
    fun `a wrong Isha time later than Fajr doesn't mix up the order`() {
        val timetable = Timetable(listOf(summerDay("2026-06-23", isha = "03:30")))
        assertAthans(timetable, "2026-06-24T01:00", moment(MAGHRIB, "2026-06-23T21:15"), moment(FAJR, "2026-06-24T02:50"))
    }

    @Test
    fun `a range is sorted, without its start and with its end`() {
        assertEquals(
            listOf(
                moment(ASR, "2026-12-31T15:20"), moment(MAGHRIB, "2026-12-31T17:06"), moment(ISHA, "2026-12-31T18:45"),
                moment(FAJR, "2027-01-01T06:59"), moment(DUHR, "2027-01-01T13:02"),
            ),
            winter.athansBetween(at("2026-12-31T13:02"), at("2027-01-01T13:02")),
        )
        assertEquals(
            listOf(moment(FAJR, "2027-01-01T06:59"), moment(JUMUAH, "2027-01-01T13:30")),
            winter.prayersBetween(at("2026-12-31T18:45"), at("2027-01-01T13:30")),
        )
        assertEquals(
            emptyList<PrayerMoment>(),
            winter.athansBetween(at("2026-12-31T13:02"), at("2026-12-31T13:02")),
        )
    }

    @Test
    fun `keeps UTC-7 in winter and uses the old rules before`() {
        fun fajr(date: String) = Timetable(listOf(wednesday)).listFor(LocalDate.parse(date)).first().at
        assertEquals(Instant.parse("2025-07-01T13:57:00Z"), fajr("2025-07-01"))
        assertEquals(Instant.parse("2026-03-07T14:57:00Z"), fajr("2026-03-07"))
        assertEquals(Instant.parse("2026-03-08T13:57:00Z"), fajr("2026-03-08"))
        assertEquals(Instant.parse("2026-11-01T13:57:00Z"), fajr("2026-11-01"))
        assertEquals(Instant.parse("2026-12-30T13:57:00Z"), fajr("2026-12-30"))
    }

    @Test
    fun `the time zone and language of the watch don't matter`() {
        val originalZone = TimeZone.getDefault()
        val originalLocale = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("ar-EG"))
            for (zone in listOf("Asia/Tokyo", "Pacific/Honolulu")) {
                TimeZone.setDefault(TimeZone.getTimeZone(zone))
                assertAthans(
                    winter, "2026-12-30T23:30", moment(ISHA, "2026-12-30T18:44"), moment(FAJR, "2026-12-31T06:58"),
                )
                assertPrayers(
                    winter, "2027-01-01T13:15", moment(FAJR, "2027-01-01T06:59"), moment(JUMUAH, "2027-01-01T13:30"),
                )
            }
        } finally {
            TimeZone.setDefault(originalZone)
            Locale.setDefault(originalLocale)
        }
    }
}

package com.kelownamasjid.wear.time

import com.kelownamasjid.wear.alerts.DEC_30
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.day
import java.time.LocalDate
import java.time.chrono.HijrahDate
import java.time.temporal.ChronoField
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HijriDateTest {
    @Test
    fun `is the same as in Java's calendar until 1450`() {
        generateSequence(LocalDate.of(2025, 6, 26)) { it.plusDays(1) }.takeWhile { it < LocalDate.of(2029, 5, 14) }.forEach {
            val expected = HijrahDate.from(it)
            fun field(field: ChronoField) = expected[field]
            assertEquals(
                HijriDate(field(ChronoField.YEAR), field(ChronoField.MONTH_OF_YEAR), field(ChronoField.DAY_OF_MONTH)),
                hijriDate(it),
            )
        }
    }

    /** What the mobile app shows, from its package hijri. */
    @Test
    fun `Ramadan begins as in the mobile app`() {
        val starts = mapOf(
            1448 to "2027-02-08", 1449 to "2028-01-28", 1450 to "2029-01-16", 1451 to "2030-01-05",
            1455 to "2033-11-23", 1460 to "2038-09-30", 1480 to "2058-02-24", 1500 to "2077-07-21",
        )
        for ((year, start) in starts) assertEquals(HijriDate(year, RAMADAN, 1), hijriDate(LocalDate.parse(start)))
    }

    @Test
    fun `ends with the table`() {
        assertNull(hijriDate(LocalDate.of(2025, 6, 25)))
        assertEquals(HijriDate(1447, 1, 1), hijriDate(LocalDate.of(2025, 6, 26)))
        assertEquals(1500, hijriDate(LocalDate.of(2077, 11, 16))?.year)
        assertNull(hijriDate(LocalDate.of(2077, 11, 17)))
    }

    @Test
    fun `changes at Maghrib and not at midnight`() {
        val timetable = Timetable(listOf(day(DEC_30), day(DEC_30.plusDays(1))))
        fun day(now: String, correction: Int = 0) = timetable.hijriDate(at(now), correction)?.day
        assertEquals(21, day("00:00"))
        assertEquals(21, day("17:04:59"))
        assertEquals(22, day("17:05"))
        assertEquals(22, day("2026-12-31T00:00"))
        assertEquals(20, day("13:55", correction = -1))
        assertEquals(23, day("17:05", correction = 1))
        assertEquals("without times", 21, Timetable(emptyList()).hijriDate(at("20:00"), 0)?.day)
    }
}

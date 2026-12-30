package com.kelownamasjid.wear.time

import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Test

class KelownaTimeTest {
    // Same rules as Vancouver before the change, and still UTC-8 in winter after it: what older zone data says
    private val outdatedZone = ZoneId.of("America/Los_Angeles")

    // What newer zone data says from the change on
    private val updatedZone = ZoneId.of("America/Vancouver")

    private fun assertSame(instant: String, local: String) {
        val expectedInstant = Instant.parse(instant)
        val expectedLocal = LocalDateTime.parse(local)
        val date = expectedLocal.toLocalDate()
        val time = expectedLocal.toLocalTime()

        assertEquals(expectedInstant, KelownaTime.toInstant(date, time))
        assertEquals(expectedLocal, KelownaTime.toLocal(expectedInstant))
        assertEquals(date, KelownaTime.date(expectedInstant))
        for (zone in listOf(outdatedZone, updatedZone)) {
            assertEquals("$zone", expectedInstant, KelownaTime.toInstant(date, time, zone))
            assertEquals("$zone", expectedLocal, KelownaTime.toLocal(expectedInstant, zone))
        }
    }

    @Test
    fun `the outdated zone in these tests is really outdated`() {
        assertEquals(ZoneOffset.ofHours(-8), outdatedZone.rules.getOffset(Instant.parse("2027-01-01T00:00:00Z")))
    }

    @Test
    fun `summer and winter time before the change`() {
        assertSame("2025-07-01T20:00:00Z", "2025-07-01T13:00:00")
        assertSame("2025-12-01T21:00:00Z", "2025-12-01T13:00:00")
        assertSame("2026-01-01T07:59:00Z", "2025-12-31T23:59:00")
    }

    @Test
    fun `both sides of the change`() {
        assertSame("2026-03-08T09:59:59Z", "2026-03-08T01:59:59")
        assertSame("2026-03-08T10:00:00Z", "2026-03-08T03:00:00")
    }

    @Test
    fun `a time that was skipped at the change is an hour later`() {
        assertEquals(
            Instant.parse("2026-03-08T10:30:00Z"),
            KelownaTime.toInstant(LocalDate.of(2026, 3, 8), LocalTime.of(2, 30)),
        )
    }

    @Test
    fun `stays on UTC-7 after the change`() {
        assertSame("2026-07-01T20:00:00Z", "2026-07-01T13:00:00")
        // The night older zone data goes back to UTC-8
        assertSame("2026-11-01T08:30:00Z", "2026-11-01T01:30:00")
        assertSame("2026-11-01T09:30:00Z", "2026-11-01T02:30:00")
        assertSame("2026-12-30T20:02:00Z", "2026-12-30T13:02:00")
        assertSame("2027-01-01T06:59:59Z", "2026-12-31T23:59:59")
        assertSame("2027-01-01T07:00:00Z", "2027-01-01T00:00:00")
        // And the spring night it changes again
        assertSame("2027-03-14T09:30:00Z", "2027-03-14T02:30:00")
    }
}

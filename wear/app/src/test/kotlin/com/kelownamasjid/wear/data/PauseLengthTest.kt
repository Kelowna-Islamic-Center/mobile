package com.kelownamasjid.wear.data

import com.kelownamasjid.wear.alerts.at
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PauseLengthTest {
    @Test
    fun `ends at a whole minute, and tomorrow at midnight in Kelowna`() {
        fun ends(now: String) = PauseLength.entries.map { it.end(at(now)) }
        assertEquals(
            listOf("14:55", "2026-12-31T00:00", "2027-01-02T13:55", "2027-01-06T13:55").map(::at),
            ends("13:55:42"),
        )
        assertEquals(at("2026-12-31T00:00"), PauseLength.UNTIL_TOMORROW.end(at("23:59:59")))
        assertEquals(at("2026-12-31T00:00"), PauseLength.UNTIL_TOMORROW.end(at("00:00")))
        assertEquals(at("2026-12-31T00:30"), PauseLength.HOUR.end(at("23:30")))
    }

    @Test
    fun `an end that no choice can have doesn't count`() {
        val settings = Settings(pausedUntil = at("2027-01-06T13:55"))
        assertEquals(at("2027-01-06T13:55"), settings.pauseEnd(at("13:55")))
        assertEquals("the clock was corrected", at("2027-01-06T13:55"), settings.pauseEnd(at("13:50")))
        assertNull(settings.pauseEnd(at("2027-01-06T13:55")))
        assertNull(settings.pauseEnd(at("2026-12-01T00:00")))
    }
}

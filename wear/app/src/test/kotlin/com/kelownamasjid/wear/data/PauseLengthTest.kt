package com.kelownamasjid.wear.data

import com.kelownamasjid.wear.alerts.at
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PauseLengthTest {
    @Test
    fun `ends at a whole minute, and tomorrow at midnight in Kelowna`() {
        fun ends(now: String) = PauseLength.entries.map { it.startingAt(at(now)).until }
        assertEquals(
            listOf("14:55", "2026-12-31T00:00", "2027-01-02T13:55", "2027-01-06T13:55").map(::at),
            ends("13:55:42"),
        )
        assertEquals(at("2026-12-31T00:00"), PauseLength.UNTIL_TOMORROW.startingAt(at("23:59:59")).until)
        assertEquals(at("2026-12-31T00:00"), PauseLength.UNTIL_TOMORROW.startingAt(at("00:00")).until)
        assertEquals(at("2026-12-31T00:30"), PauseLength.HOUR.startingAt(at("23:30")).until)
    }

    private fun paused(length: PauseLength, clock: String) = Settings(pause = length.startingAt(at(clock)))

    @Test
    fun `counts from its start, or a little earlier, until its end`() {
        val settings = paused(PauseLength.HOUR, "13:55")
        assertEquals(at("14:55"), settings.pauseEnd(at("13:55")))
        assertEquals("the clock was corrected by a minute", at("14:55"), settings.pauseEnd(at("13:54")))
        assertEquals(at("14:55"), settings.pauseEnd(at("13:45")))
        assertNull(settings.pauseEnd(at("13:44:59")))
        assertEquals(at("14:55"), settings.pauseEnd(at("14:54:59")))
        assertNull(settings.pauseEnd(at("14:55")))
    }

    @Test
    fun `a pause from a clock that was ahead costs no more than its own length`() {
        for ((ahead, length) in listOf(20L to PauseLength.HOUR, 5L to PauseLength.HOUR, 5L to PauseLength.WEEK)) {
            val now = at("13:55")
            val settings = Settings(pause = length.startingAt(now + Duration.ofDays(ahead)))
            val hours = (0L..24 * 30).filter { settings.pauseEnd(now + Duration.ofHours(it)) != null }
            assertEquals("not before that time comes", ahead * 24, hours.first())
            assertEquals(if (length == PauseLength.HOUR) 1 else 7 * 24, hours.size)
        }
    }

    @Test
    fun `a pause from a clock that was behind is over once it is right`() {
        val settings = paused(PauseLength.HOUR, "2026-12-25T13:55")
        assertEquals(at("2026-12-25T14:55"), settings.pauseEnd(at("2026-12-25T14:00")))
        assertNull(settings.pauseEnd(at("13:55")))
    }
}

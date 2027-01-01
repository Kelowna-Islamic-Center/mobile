package com.kelownamasjid.wear.ui.main

import com.kelownamasjid.wear.alerts.at
import org.junit.Assert.assertEquals
import org.junit.Test

class TimeLeftTest {
    private val asr = at("15:19")

    private fun left(now: String) = timeLeft(at(now), asr)

    @Test
    fun `minutes are rounded up`() {
        assertEquals(TimeLeft(1, 24, 0), left("13:55"))
        assertEquals(TimeLeft(1, 24, 0), left("13:55:59.999"))
        assertEquals(TimeLeft(1, 23, 0), left("13:56"))
        assertEquals(TimeLeft(1, 0, 0), left("14:19"))
        assertEquals(TimeLeft(0, 59, 0), left("14:20"))
        assertEquals(TimeLeft(0, 2, 0), left("15:17:59"))
        assertEquals(TimeLeft(12, 13, 0), timeLeft(at("18:44"), at("2026-12-31T06:57")))
    }

    @Test
    fun `seconds in the last minute`() {
        assertEquals(TimeLeft(0, 1, 0), left("15:18"))
        assertEquals(TimeLeft(0, 0, 59), left("15:18:01"))
        assertEquals(TimeLeft(0, 0, 1), left("15:18:59.999"))
    }

    @Test
    fun `only whole minutes on a dimmed display`() {
        fun left(now: String) = timeLeft(at(now), asr, withSeconds = false)
        assertEquals(TimeLeft(0, 2, 0), left("15:17:59"))
        assertEquals(TimeLeft(0, 1, 0), left("15:18:18"))
        assertEquals(TimeLeft(0, 1, 0), left("15:18:59.999"))
        assertEquals(20_000, millisUntilChange(at("15:18:40"), asr, withSeconds = false))
    }

    @Test
    fun `changes with the minute, and with the second in the last minute`() {
        assertEquals(60_000, millisUntilChange(at("13:55"), asr))
        assertEquals(500, millisUntilChange(at("13:55:59.500"), asr))
        assertEquals(1, millisUntilChange(at("15:17:59.999"), asr))
        assertEquals(1_000, millisUntilChange(at("15:18"), asr))
        assertEquals(300, millisUntilChange(at("15:18:59.700"), asr))
        assertEquals(20_000, millisUntilChange(at("15:18:40"), next = null))
    }
}

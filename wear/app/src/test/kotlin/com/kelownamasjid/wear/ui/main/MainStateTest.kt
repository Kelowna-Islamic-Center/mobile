package com.kelownamasjid.wear.ui.main

import com.kelownamasjid.wear.alerts.DEC_30
import com.kelownamasjid.wear.alerts.WINTER_TIMES
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.day
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.Timetable
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MainStateTest {
    private val winter = Timetable((-1L..4L).map { day(DEC_30.plusDays(it)) })

    private fun MainState.highlighted() = rows.filter { it.status == RowStatus.NEXT }.map { it.moment.prayer }
    private fun MainState.past() = rows.filter { it.status == RowStatus.PAST }.map { it.moment.prayer }

    @Test
    fun `in the afternoon`() {
        val state = MainState(winter, at("14:10"))
        assertEquals(DEC_30, state.date)
        assertEquals(at("15:19"), state.next?.at)
        assertEquals(listOf(PrayerId.ASR), state.highlighted())
        assertEquals(listOf(PrayerId.FAJR, PrayerId.SHUROOQ, PrayerId.DUHR), state.past())
        assertEquals("69 of 138 minutes", 0.5f, state.progress, 0.001f)
    }

    @Test
    fun `the prayer moment itself belongs to the next one`() {
        assertEquals(listOf(PrayerId.ASR), MainState(winter, at("15:18:59")).highlighted())
        val state = MainState(winter, at("15:19"))
        assertEquals(listOf(PrayerId.MAGHRIB), state.highlighted())
        assertEquals(0f, state.progress)
    }

    @Test
    fun `before Fajr the ring began at yesterday's Isha`() {
        val state = MainState(winter, at("00:00"))
        assertEquals(DEC_30, state.date)
        assertEquals(listOf(PrayerId.FAJR), state.highlighted())
        assertEquals(emptyList<PrayerId>(), state.past())
        assertEquals("316 of 733 minutes", 316f / 733, state.progress, 0.001f)
    }

    @Test
    fun `after Isha nothing is highlighted until midnight`() {
        for (time in listOf("18:44", "23:59:59")) {
            val state = MainState(winter, at(time))
            assertEquals(DEC_30, state.date)
            assertEquals(at("2026-12-31T06:57"), state.next?.at)
            assertEquals(emptyList<PrayerId>(), state.highlighted())
            assertEquals(6, state.past().size)
        }
    }

    @Test
    fun `on Friday Jumuah is highlighted, Duhr never`() {
        fun friday(time: String) = MainState(winter, at("2027-01-01T$time"))
        assertEquals(PrayerId.JUMUAH, friday("12:00").rows[3].moment.prayer)
        assertEquals(listOf(PrayerId.JUMUAH), friday("12:00").highlighted())
        assertEquals(RowStatus.LATER, friday("12:00").rows[2].status)
        assertEquals(listOf(PrayerId.JUMUAH), friday("13:10").highlighted())
        assertEquals(RowStatus.PAST, friday("13:10").rows[2].status)
        assertEquals(listOf(PrayerId.ASR), friday("13:30").highlighted())
        assertEquals("Duhr doesn't restart the ring", 373f / 393, friday("13:10").progress, 0.001f)
    }

    @Test
    fun `until an Isha after midnight the list stays on its evening`() {
        val summerTimes = WINTER_TIMES + mapOf(PrayerId.MAGHRIB to "21:10", PrayerId.ISHA to "00:10")
        val june24 = LocalDate.of(2026, 6, 24)
        val summer = Timetable((-1L..2L).map { day(june24.plusDays(it), summerTimes) })

        for (time in listOf("2026-06-24T22:00", "2026-06-25T00:09")) {
            val state = MainState(summer, at(time))
            assertEquals(june24, state.date)
            assertEquals(listOf(PrayerId.ISHA), state.highlighted())
            assertEquals(5, state.past().size)
        }
        val after = MainState(summer, at("2026-06-25T00:10"))
        assertEquals(june24.plusDays(1), after.date)
        assertEquals(listOf(PrayerId.FAJR), after.highlighted())
        assertEquals("this evening's Isha is still to come", emptyList<PrayerId>(), after.past())
    }

    @Test
    fun `old times say where they are from`() {
        assertNull(MainState(winter, at("14:10")).timesFrom)
        val old = MainState(Timetable(listOf(day(DEC_30.minusDays(2)))), at("14:10"))
        assertEquals(DEC_30, old.date)
        assertEquals(DEC_30.minusDays(2), old.timesFrom)
        assertEquals(listOf(PrayerId.ASR), old.highlighted())
    }

    @Test
    fun `without times`() {
        val state = MainState(Timetable(emptyList()), at("14:10"))
        assertNull(state.next)
        assertTrue(state.rows.isEmpty())
        assertNull(state.timesFrom)
    }
}

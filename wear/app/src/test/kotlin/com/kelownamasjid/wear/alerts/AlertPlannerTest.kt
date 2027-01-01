package com.kelownamasjid.wear.alerts

import com.kelownamasjid.wear.alerts.AlertKind.ATHAN
import com.kelownamasjid.wear.alerts.AlertKind.REMINDER
import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerId.ASR
import com.kelownamasjid.wear.time.PrayerId.DUHR
import com.kelownamasjid.wear.time.PrayerId.FAJR
import com.kelownamasjid.wear.time.PrayerId.ISHA
import com.kelownamasjid.wear.time.PrayerId.JUMUAH
import com.kelownamasjid.wear.time.PrayerId.MAGHRIB
import com.kelownamasjid.wear.time.Timetable
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AlertPlannerTest {
    private val winter = Timetable(listOf(day(DEC_30), day(DEC_30.plusDays(1))))

    private fun plan(now: String, settings: Settings = Settings(), timetable: Timetable = winter) =
        AlertPlanner.plan(timetable, settings, at(now))

    private fun athan(prayer: PrayerId, time: String) = Alert(ATHAN, prayer, at(time))
    private fun reminder(prayer: PrayerId, athan: String, trigger: String) = Alert(REMINDER, prayer, at(athan), at(trigger))

    @Test
    fun `plans every athan of the next 48 hours by default`() {
        val alerts = plan("15:19").alerts
        assertEquals(
            listOf(
                athan(MAGHRIB, "17:05"), athan(ISHA, "18:44"),
                athan(FAJR, "2026-12-31T06:57"), athan(DUHR, "2026-12-31T13:01"), athan(ASR, "2026-12-31T15:19"),
                athan(MAGHRIB, "2026-12-31T17:05"), athan(ISHA, "2026-12-31T18:44"),
                athan(FAJR, "2027-01-01T06:57"), athan(DUHR, "2027-01-01T13:01"), athan(ASR, "2027-01-01T15:19"),
            ),
            alerts,
        )
    }

    @Test
    fun `athans and reminders have a switch for each prayer`() {
        val settings = Settings(athans = setOf(ASR), reminders = setOf(ASR, ISHA), reminderMinutes = mapOf(ASR to 15, ISHA to 45, FAJR to 5))
        assertEquals(
            listOf(reminder(ASR, "15:19", "15:04"), athan(ASR, "15:19"), reminder(ISHA, "18:44", "17:59")),
            plan("12:00", settings).alerts.take(3),
        )
    }

    @Test
    fun `leaves out a reminder whose time has passed, but not its athan`() {
        val settings = Settings(reminders = setOf(ASR))
        assertEquals(athan(ASR, "15:19"), plan("15:09", settings).alerts.first())
        assertEquals(reminder(ASR, "15:19", "15:09"), plan("15:08", settings).alerts.first())
    }

    @Test
    fun `includes a reminder just before the end whose athan is after it`() {
        val settings = Settings(athans = emptySet(), reminders = setOf(ASR))
        assertEquals(reminder(ASR, "2027-01-01T15:19", "2027-01-01T15:09"), plan("15:09", settings).alerts.last())
    }

    @Test
    fun `on Fridays alerts at Duhr, and only wakes at Jumuah`() {
        val planned = plan("2027-01-01T12:00")
        assertEquals(listOf(athan(DUHR, "2027-01-01T13:01"), athan(ASR, "2027-01-01T15:19")), planned.alerts.take(2))
        assertEquals(listOf(at("2027-01-01T13:01"), at("2027-01-01T13:30")), planned.wakeTimes.take(2))
        assertTrue(planned.alerts.none { it.trigger == at("2027-01-01T13:30") })
    }

    @Test
    fun `on Fridays the reminder is for Jumuah instead of Duhr`() {
        fun reminders(now: String, vararg prayers: PrayerId) = plan(now, Settings(athans = emptySet(), reminders = prayers.toSet()))
            .alerts
        val thursday = reminder(DUHR, "2026-12-31T13:01", "2026-12-31T12:51")
        val friday = reminder(JUMUAH, "2027-01-01T13:30", "2027-01-01T13:20")
        assertEquals(listOf(thursday, friday), reminders("2026-12-31T12:00", DUHR, JUMUAH))
        assertEquals("Duhr alone has none on Friday", listOf(thursday), reminders("2026-12-31T12:00", DUHR))
        assertEquals("Jumuah alone has none on other days", listOf(friday), reminders("2026-12-31T12:00", JUMUAH))
        assertEquals(emptyList<Alert>(), reminders("2027-01-01T13:20", JUMUAH))
    }

    @Test
    fun `on Fridays without a time for Jumuah there is no reminder before Duhr either`() {
        val friday = LocalDate.of(2027, 1, 1)
        val timetable = Timetable(listOf(day(friday, WINTER_TIMES - JUMUAH)))
        val settings = Settings(athans = emptySet(), reminders = setOf(DUHR, JUMUAH))
        assertEquals(
            listOf(reminder(DUHR, "2027-01-02T13:01", "2027-01-02T12:51")),
            plan("2027-01-01T12:00", settings, timetable).alerts,
        )
    }

    @Test
    fun `reminds up to 60 minutes before, across midnight and the end of the range`() {
        val summer = Timetable(
            listOf(day(LocalDate.of(2026, 6, 23), mapOf(MAGHRIB to "21:15", ISHA to "00:05"))),
        )
        val settings = Settings(athans = emptySet(), reminders = setOf(ISHA), reminderMinutes = mapOf(ISHA to 60))
        assertEquals(
            listOf(
                reminder(ISHA, "2026-06-24T00:05", "2026-06-23T23:05"),
                reminder(ISHA, "2026-06-25T00:05", "2026-06-24T23:05"),
            ),
            plan("2026-06-23T22:30", settings, summer).alerts,
        )
        val last = plan("2026-06-22T23:05", settings, summer).alerts.last()
        assertEquals("its Isha is after the range", reminder(ISHA, "2026-06-25T00:05", "2026-06-24T23:05"), last)
    }

    @Test
    fun `a pause leaves out what is before its end`() {
        fun first(until: String, settings: Settings = Settings()) =
            plan("15:00", settings.copy(pause = pauseUntil(at(until)))).alerts.first()
        assertEquals(athan(ASR, "15:19"), first("15:19"))
        assertEquals(athan(MAGHRIB, "17:05"), first("15:20"))
        assertEquals(athan(FAJR, "2026-12-31T06:57"), first("2026-12-31T00:00"))
        // The reminder is before the end, its athan after it
        val reminders = Settings(reminders = setOf(MAGHRIB), reminderMinutes = mapOf(MAGHRIB to 60))
        assertEquals(athan(MAGHRIB, "17:05"), first("16:06", reminders))
        assertEquals(reminder(MAGHRIB, "17:05", "16:05"), first("16:05", reminders))
    }

    @Test
    fun `a pause keeps every wake time, and one that is over changes nothing`() {
        val paused = plan("15:00", Settings(pause = pauseUntil(at("2027-01-06T15:00"))))
        assertTrue(paused.alerts.isEmpty())
        assertEquals(plan("15:00").wakeTimes, paused.wakeTimes)
        assertEquals(plan("15:00"), plan("15:00", Settings(pause = pauseUntil(at("15:00")))))
    }

    @Test
    fun `an Isha after midnight belongs to the day before`() {
        val summer = Timetable(
            listOf(day(LocalDate.of(2026, 6, 23), mapOf(MAGHRIB to "21:15", ISHA to "00:05"))),
        )
        val settings = Settings(reminders = setOf(ISHA))
        assertEquals(
            listOf(
                reminder(ISHA, "2026-06-24T00:05", "2026-06-23T23:55"),
                athan(ISHA, "2026-06-24T00:05"),
                athan(MAGHRIB, "2026-06-24T21:15"),
            ),
            plan("2026-06-23T22:00", settings, summer).alerts.take(3),
        )
    }

    @Test
    fun `wakes at every athan even if all alerts are off`() {
        val planned = plan("15:19", Settings(athans = emptySet()))
        assertTrue(planned.alerts.isEmpty())
        assertEquals(listOf("17:05", "18:44", "2026-12-31T06:57").map(::at), planned.wakeTimes.take(3))
    }

    @Test
    fun `plans nothing without saved times`() {
        assertEquals(Planned(emptyList(), emptyList()), plan("12:00", timetable = Timetable(emptyList())))
    }
}

package com.kelownamasjid.wear.data

import android.app.Application
import com.kelownamasjid.wear.time.DayTimes
import com.kelownamasjid.wear.time.PrayerId
import java.time.LocalDate
import java.time.LocalTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class PrayerTimesStoreTest {
    private val context: Application = RuntimeEnvironment.getApplication()
    private val today = LocalDate.of(2026, 12, 30)

    private fun day(date: LocalDate, method: CalculationMethod = CalculationMethod.HANAFI) =
        SavedDay(DayTimes(date, mapOf(PrayerId.FAJR to LocalTime.of(6, 57), PrayerId.ISHA to LocalTime.of(0, 5))), method)

    private fun save(date: LocalDate) = PrayerTimesStore(context).save(day(date), day(date.plusDays(1)))
    private fun savedDates() = PrayerTimesStore(context).load().map { it.day.date }

    private fun write(json: String) =
        context.deviceProtectedPreferences("prayer_times").edit().putString("days", json).commit()

    @Test
    fun `saved times survive a restart`() {
        val days = listOf(day(today, CalculationMethod.HANBALI), day(today.plusDays(1), CalculationMethod.HANBALI))
        assertTrue(PrayerTimesStore(context).save(days[0], days[1]))
        assertEquals(days, PrayerTimesStore(context).load())
    }

    @Test
    fun `keeps the week before`() {
        for (i in 0L..10) save(today.plusDays(i))
        assertEquals((3L..11).map(today::plusDays), savedDates())
    }

    @Test
    fun `keeps the newest day however old it is, until there is a newer one`() {
        save(today.minusDays(60))
        assertEquals(listOf(today.minusDays(60), today.minusDays(59)), savedDates())
        save(today)
        assertEquals(listOf(today, today.plusDays(1)), savedDates())
    }

    @Test
    fun `drops days that were saved while the watch's clock was ahead`() {
        save(today.plusDays(30))
        save(today)
        assertEquals(listOf(today, today.plusDays(1)), savedDates())
    }

    @Test
    fun `unreadable data is the same as none`() {
        for (json in listOf("", "{", "{}", "[null, 1, {}]")) {
            write(json)
            assertEquals(json, emptyList<LocalDate>(), savedDates())
        }
        context.deviceProtectedPreferences("prayer_times").edit().putInt("days", 1).commit()
        assertEquals(emptyList<LocalDate>(), savedDates())
        save(today)
        assertEquals(listOf(today, today.plusDays(1)), savedDates())
    }

    @Test
    fun `an unreadable day doesn't spoil the others`() {
        write(
            """[{"date":"2026-12-30","method":"HANAFI","times":{"fajr":"06:57"}},
                {"date":"2026-13-31","method":"HANAFI","times":{"fajr":"06:57"}},
                {"date":"2026-12-29","method":"HANAFI","times":{"fajr":"soon"}},
                {"date":"2026-12-28","method":"HANAFI","times":{}},
                {"date":"2026-12-27","method":"other","times":{"fajr":"06:57"}}]""",
        )
        assertEquals(listOf(today), savedDates())
    }
}

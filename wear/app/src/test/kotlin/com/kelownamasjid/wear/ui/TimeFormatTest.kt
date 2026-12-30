package com.kelownamasjid.wear.ui

import android.app.Application
import android.provider.Settings
import com.kelownamasjid.wear.alerts.DEC_30
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.time.HijriDate
import java.util.TimeZone
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class TimeFormatTest {
    private val context: Application = RuntimeEnvironment.getApplication()
    private val zone = TimeZone.getDefault()

    @After
    fun tearDown() = TimeZone.setDefault(zone)

    private fun format(time: String, language: Language) = context.inLanguage(language).formatTime(at(time))

    private fun set24Hours(is24Hours: Boolean) =
        Settings.System.putString(context.contentResolver, Settings.System.TIME_12_24, if (is24Hours) "24" else "12")

    @Test
    fun `12 hours in both languages, in Kelowna's time`() {
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Tokyo"))
        set24Hours(false)
        for ((time, english, arabic) in listOf(
            Triple("00:05", "12:05 AM", "12:05 ص"),
            Triple("06:57", "6:57 AM", "6:57 ص"),
            Triple("12:00", "12:00 PM", "12:00 م"),
            Triple("15:19", "3:19 PM", "3:19 م"),
        )) {
            assertEquals(english, format(time, Language.ENGLISH))
            assertEquals(arabic, format(time, Language.ARABIC))
        }
    }

    @Test
    fun `24 hours in both languages`() {
        set24Hours(true)
        for (language in Language.entries) {
            assertEquals("15:19", format("15:19", language))
            assertEquals("0:05", format("00:05", language))
        }
    }

    @Test
    fun `without a setting the watch's language decides, not the app's`() {
        Settings.System.putString(context.contentResolver, Settings.System.TIME_12_24, null)
        RuntimeEnvironment.setQualifiers("+de-rDE")
        assertEquals("15:19", format("15:19", Language.ENGLISH))
        RuntimeEnvironment.setQualifiers("+en-rUS")
        assertEquals("3:19 م", format("15:19", Language.ARABIC))
    }

    @Test
    fun `the clock is the watch's own`() {
        TimeZone.setDefault(TimeZone.getTimeZone("America/Toronto"))
        set24Hours(false)
        assertEquals("3:55", context.formatClock(at("13:55")))
        set24Hours(true)
        assertEquals("15:55", context.formatClock(at("13:55")))
    }

    @Test
    fun `knows if the watch's clock differs from Kelowna's`() {
        fun isSame(zone: String, now: String = "13:55"): Boolean {
            TimeZone.setDefault(TimeZone.getTimeZone(zone))
            return isWatchOnKelownaTime(at(now))
        }
        assertTrue(isSame("GMT-7"))
        assertTrue("another zone with the same time", isSame("America/Phoenix"))
        assertFalse("old zone data for Vancouver", isSame("GMT-8"))
        assertFalse(isSame("America/Toronto"))
        // Los Angeles still changes, as a watch with old data believes of Kelowna
        assertTrue(isSame("America/Los_Angeles", "2026-07-01T12:00"))
        assertFalse(isSame("America/Los_Angeles", "2026-12-30T12:00"))
    }

    @Test
    fun `dates have Western digits in both languages`() {
        assertEquals("Wed 30 Dec", context.inLanguage(Language.ENGLISH).formatWeekdayAndDate(DEC_30))
        assertEquals("الأربعاء 30 ديسمبر", context.inLanguage(Language.ARABIC).formatWeekdayAndDate(DEC_30))
    }

    @Test
    fun `the end of a pause is a time, with the date if it isn't within a day`() {
        set24Hours(false)
        fun ends(end: String, now: String) =
            listOf(Language.ENGLISH, Language.ARABIC).map { context.inLanguage(it).formatPauseEnd(at(end), at(now)) }
        assertEquals(listOf("12:00 AM", "12:00 ص"), ends("2026-12-31T00:00", now = "13:55"))
        assertEquals(listOf("2 Jan, 1:55\u00A0PM", "2 يناير، 1:55\u00A0م"), ends("2027-01-02T13:55", now = "13:55"))
        val english = context.inLanguage(Language.ENGLISH)
        assertEquals("2 Jan", english.formatPauseEndBriefly(at("2027-01-02T13:55"), at("13:55")))
        assertEquals("12:00 AM", english.formatPauseEndBriefly(at("2026-12-31T00:00"), at("13:55")))
        assertEquals(listOf("1:55 PM", "1:55 م"), ends("2027-01-02T13:55", now = "2027-01-01T13:55"))
    }

    @Test
    fun `Hijri dates in both languages`() {
        val date = HijriDate(1448, 9, 1)
        assertEquals("1 Ramadan 1448", context.inLanguage(Language.ENGLISH).formatHijriDate(date))
        assertEquals("1 رمضان 1448", context.inLanguage(Language.ARABIC).formatHijriDate(date))
        assertEquals("29 Dhul Hijjah", context.inLanguage(Language.ENGLISH).formatHijriDay(HijriDate(1448, 12, 29)))
    }
}

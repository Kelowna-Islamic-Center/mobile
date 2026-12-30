package com.kelownamasjid.wear.time

import java.time.LocalTime
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PrayerTimeParserTest {
    private fun assertParsed(hour: Int, minute: Int, text: String) =
        assertEquals(text, LocalTime.of(hour, minute), parsePrayerTime(text))

    @Test
    fun `reads times with AM or PM`() {
        assertParsed(6, 57, "06:57 AM")
        assertParsed(7, 5, "7:05 AM")
        assertParsed(13, 2, "01:02 PM")
        assertParsed(23, 59, "11:59 PM")
    }

    @Test
    fun `twelve is midnight with AM and noon with PM`() {
        assertParsed(0, 0, "12:00 AM")
        assertParsed(0, 15, "12:15 AM")
        assertParsed(12, 0, "12:00 PM")
        assertParsed(12, 59, "12:59 PM")
    }

    @Test
    fun `reads the other formats the Flutter app reads`() {
        assertParsed(12, 30, "12:30 p.m.")
        assertParsed(12, 30, "12:30 P. M.")
        assertParsed(19, 5, "7:05\u202fPM")
        assertParsed(19, 5, "7:05\u00a0pm")
        assertParsed(19, 5, "  7:05pm\n")
        assertParsed(19, 5, "7:05:30 PM")
        assertParsed(19, 5, "19:05")
        assertParsed(0, 5, "0:05")
    }

    @Test
    fun `anything else is null`() {
        listOf(
            "", " ", "No Internet", "null", "7", "7 AM", "7:5 AM", "24:00", "25:00", "13:00 PM", "0:30 AM",
            "7:61 AM", "19:60", "-7:05 AM", "107:05 AM", "7:05 XM", "7:05 AM today", "at 7:05 AM", "7:05 ص", "٧:٠٥ AM",
        ).forEach { assertNull(it, parsePrayerTime(it)) }
    }

    @Test
    fun `does not depend on the language of the device`() {
        val original = Locale.getDefault()
        try {
            for (tag in listOf("ar-EG-u-nu-arab", "tr-TR")) {
                Locale.setDefault(Locale.forLanguageTag(tag))
                assertParsed(6, 57, "06:57 AM")
                assertParsed(18, 57, "06:57 PM")
            }
        } finally {
            Locale.setDefault(original)
        }
    }
}

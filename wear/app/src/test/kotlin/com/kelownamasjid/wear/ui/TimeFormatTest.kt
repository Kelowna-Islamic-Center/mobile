package com.kelownamasjid.wear.ui

import android.app.Application
import android.provider.Settings
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.data.Language
import java.util.TimeZone
import org.junit.After
import org.junit.Assert.assertEquals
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
}

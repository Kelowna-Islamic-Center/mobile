package com.kelownamasjid.wear.ui.settings

import android.app.Application
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.ui.inLanguage
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class SummariesTest {
    private val app: Application = RuntimeEnvironment.getApplication()
    private val english = app.inLanguage(Language.ENGLISH)
    private val arabic = app.inLanguage(Language.ARABIC)

    private fun prayers(count: Int) = ATHAN_PRAYERS.take(count).toSet()

    @Test
    fun athan() {
        val texts = listOf(0, 1, 2, 5).map { count ->
            val settings = Settings(athans = prayers(count))
            english.athanSummary(settings) to arabic.athanSummary(settings)
        }
        assertEquals(
            listOf(
                "Off" to "متوقف",
                "On for 1 prayer" to "مفعّل لصلاة واحدة",
                "On for 2 prayers" to "مفعّل لصلاتين",
                "On for 5 prayers" to "مفعّل لـ5 صلوات",
            ),
            texts,
        )
    }

    @Test
    fun reminder() {
        fun texts(count: Int, minutes: Int) = Settings(reminders = prayers(count), minutesBefore = minutes).let {
            english.reminderSummary(it) to arabic.reminderSummary(it)
        }
        assertEquals("Off" to "متوقف", texts(0, 10))
        assertEquals("10 minutes before, 1 prayer" to "قبل 10 دقائق، صلاة واحدة", texts(1, 10))
        assertEquals("15 minutes before, 2 prayers" to "قبل 15 دقيقة، صلاتان", texts(2, 15))
        assertEquals("5 minutes before, 3 prayers" to "قبل 5 دقائق، 3 صلوات", texts(3, 5))
    }
}

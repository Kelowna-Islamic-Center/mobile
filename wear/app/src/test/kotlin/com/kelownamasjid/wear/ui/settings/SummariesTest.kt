package com.kelownamasjid.wear.ui.settings

import android.app.Application
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId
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
        val settings = Settings().withReminder(PrayerId.FAJR, 45).withReminder(PrayerId.JUMUAH, 5)
        fun texts(prayer: PrayerId) = english.reminderSummary(settings, prayer) to arabic.reminderSummary(settings, prayer)
        assertEquals("On for 2 prayers" to "مفعّل لصلاتين", english.reminderSummary(settings) to arabic.reminderSummary(settings))
        assertEquals("45 minutes before" to "قبل 45 دقيقة", texts(PrayerId.FAJR))
        assertEquals("5 minutes before" to "قبل 5 دقائق", texts(PrayerId.JUMUAH))
        assertEquals("Off" to "متوقف", texts(PrayerId.DUHR))
    }
}

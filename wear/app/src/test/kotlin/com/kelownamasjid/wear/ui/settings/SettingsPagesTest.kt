package com.kelownamasjid.wear.ui.settings

import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.roundScreenshots
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class SettingsPagesTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp

    @Before
    fun setUp() = app.useWinterTimes { at("13:55") }

    @Test
    fun athan() {
        app.appData.settings.update { it.copy(athans = it.athans - PrayerId.ASR) }
        roundScreenshots("athan") { AthanPage() }
        roundScreenshots("athan-end") { AthanPage(rememberTransformingLazyColumnState(6)) }
    }

    @Test
    fun reminder() {
        app.appData.settings.update { it.copy(reminders = setOf(PrayerId.FAJR)) }
        roundScreenshots("reminder") { ReminderPage(openMinutes = {}) }
    }

    @Test
    fun minutes() = roundScreenshots("minutes") { MinutesPage() }

    @Test
    fun alertType() = roundScreenshots("alert-type") { AlertTypePage() }

    @Test
    fun calculation() = roundScreenshots("calculation") { CalculationPage() }

    @Test
    fun calculationWithoutConnection() {
        app.appData.settings.update { it.copy(calculationMethod = CalculationMethod.HANBALI) }
        roundScreenshots("calculation-offline") { CalculationPage(rememberTransformingLazyColumnState(3)) }
    }

    @Test
    fun language() = roundScreenshots("language") { LanguagePage() }

    @Test
    fun largeLetters() = roundScreenshots("alert-type-large-letters", fontScale = 1.24f) { AlertTypePage() }
}

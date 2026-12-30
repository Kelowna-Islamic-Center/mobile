package com.kelownamasjid.wear.ui.main

import androidx.compose.runtime.CompositionLocalProvider
import androidx.wear.compose.foundation.LocalAmbientModeManager
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.DEC_30
import com.kelownamasjid.wear.alerts.FullScreenNotificationManager
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.day
import com.kelownamasjid.wear.alerts.pauseUntil
import com.kelownamasjid.wear.alerts.shownNotifications
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.IftarCountdown
import com.kelownamasjid.wear.data.PrayerApi
import com.kelownamasjid.wear.data.PrayerTimesStore
import com.kelownamasjid.wear.data.SavedDay
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.ui.FakeAmbientMode
import com.kelownamasjid.wear.ui.roundScreenshots
import java.time.LocalDate
import java.util.TimeZone
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager

/** Pictures of the main screen, scrolled to a different place in each. */
@RunWith(RobolectricTestRunner::class)
@Config(shadows = [FullScreenNotificationManager::class])
class MainScreenTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private val zone = TimeZone.getDefault()

    @Before
    fun setUp() {
        TimeZone.setDefault(TimeZone.getTimeZone("GMT-7"))
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        FullScreenNotificationManager.isAllowed = true
        app.useWinterTimes { at("13:55") }
    }

    @After
    fun tearDown() = TimeZone.setDefault(zone)

    private fun screenshots(name: String, item: Int = 0, fontScale: Float = 1f) = roundScreenshots(name, fontScale) {
        MainScreen(openPage = {}, rememberTransformingLazyColumnState(item))
    }

    private fun useTimesFrom(date: LocalDate, now: String) {
        val saved = SavedDay(day(date), CalculationMethod.HANAFI)
        PrayerTimesStore(app).save(saved, saved.copy(day = day(date.plusDays(1))))
        app.useData(AppData(app, PrayerApi("http://127.0.0.1:1")) { at(now) })
    }

    @Test
    fun nextPrayer() = screenshots("main")

    @Test
    fun lastMinute() {
        app.useWinterTimes { at("15:18:18") }
        screenshots("main-last-minute")
    }

    @Test
    fun dimmed() {
        fun screenshots(name: String, item: Int) = roundScreenshots(name) {
            CompositionLocalProvider(LocalAmbientModeManager provides FakeAmbientMode(isDimmed = true)) {
                MainScreen(openPage = {}, rememberTransformingLazyColumnState(item))
            }
        }
        screenshots("list-dimmed", item = 4)
        app.useWinterTimes { at("15:18:18") }
        screenshots("main-dimmed", item = 0)
        app.appData.settings.update { it.copy(pause = pauseUntil(at("16:00")), iftarCountdown = IftarCountdown.ALWAYS) }
        screenshots("main-dimmed-iftar-paused", item = 0)
        useTimesFrom(DEC_30.minusDays(3), now = "13:55")
        screenshots("main-dimmed-warning", item = 0)
    }

    /** A watch in Kelowna that doesn't know yet that winter time has ended there. */
    @Test
    fun otherClock() {
        TimeZone.setDefault(TimeZone.getTimeZone("GMT-8"))
        screenshots("list-other-clock", item = 4)
    }

    /** The widest countdown. */
    @Test
    fun largeLetters() {
        app.useWinterTimes { at("18:45") }
        screenshots("main-large-letters", fontScale = 1.24f)
        screenshots("list-large-letters", item = 4, fontScale = 1.24f)
    }

    @Test
    fun list() = screenshots("list", item = 4)

    @Test
    fun friday() {
        useTimesFrom(LocalDate.of(2027, 1, 1), now = "2027-01-01T12:00")
        screenshots("list-friday", item = 4)
    }

    @Test
    fun oldTimes() {
        useTimesFrom(DEC_30.minusDays(3), now = "13:55")
        screenshots("list-old", item = 3)
    }

    /** The warning on the first view, with the line of a pause as well. */
    @Test
    fun warning() {
        useTimesFrom(DEC_30.minusDays(3), now = "13:55")
        screenshots("main-warning")
        app.appData.settings.update { it.copy(pause = pauseUntil(at("14:55")), iftarCountdown = IftarCountdown.ALWAYS) }
        screenshots("main-warning-paused")
        screenshots("main-warning-paused-large-letters", fontScale = 1.24f)
    }

    @Test
    fun longHijriDate() {
        useTimesFrom(LocalDate.of(2026, 12, 8), now = "2026-12-08T13:55")
        screenshots("main-long-date", fontScale = 1.24f)
    }

    @Test
    fun paused() {
        app.appData.settings.update { it.copy(pause = pauseUntil(at("2027-01-06T13:55"))) }
        screenshots("main-paused")
        screenshots("list-paused", item = 8)
    }

    @Test
    fun iftar() {
        useTimesFrom(LocalDate.of(2027, 2, 8), now = "2027-02-08T12:05")
        screenshots("main-iftar")
        app.appData.settings.update { it.copy(pause = pauseUntil(at("2027-02-09T00:00"))) }
        screenshots("main-iftar-paused")
        screenshots("main-iftar-paused-large-letters", fontScale = 1.24f)
        useTimesFrom(LocalDate.of(2027, 2, 8), now = "2027-02-08T15:20")
        app.appData.settings.update { it.copy(pause = null) }
        screenshots("main-iftar-next")
    }

    @Test
    fun otherMethod() {
        app.appData.settings.update { it.copy(calculationMethod = CalculationMethod.HANBALI) }
        screenshots("list-other-method", item = 3)
    }

    @Test
    fun noTimes() {
        roundScreenshots("no-times") { NoTimes(isLoading = false, onRetry = {}) }
        roundScreenshots("no-times-large-letters", fontScale = 1.24f) { NoTimes(isLoading = false, onRetry = {}) }
        roundScreenshots("loading") { NoTimes(isLoading = true, onRetry = {}) }
    }

    @Test
    fun settings() {
        screenshots("settings", item = 11)
        screenshots("settings-end", item = 17)
    }

    @Test
    fun problem() {
        app.shownNotifications().setNotificationsEnabled(false)
        screenshots("main-problem", item = 8)
    }
}

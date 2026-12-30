package com.kelownamasjid.wear.ui.test

import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.Alert
import com.kelownamasjid.wear.alerts.AlertKind
import com.kelownamasjid.wear.alerts.AlertResult
import com.kelownamasjid.wear.alerts.FullScreenNotificationManager
import com.kelownamasjid.wear.alerts.alerts
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.shownNotifications
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.roundScreenshots
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager

@RunWith(RobolectricTestRunner::class)
@Config(shadows = [FullScreenNotificationManager::class])
class TestAlertScreenTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp

    @Before
    fun setUp() {
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        FullScreenNotificationManager.isAllowed = true
        app.useWinterTimes { at("13:55") }
        app.alerts.replan()
    }

    @Test
    fun `a test athan is planned for the next prayer`() {
        TestAlerts(app, AlertType.VIBRATE, emptyList(), next = null, log = emptyList()).athanIn(15)
        assertEquals(Alert(AlertKind.ATHAN, PrayerId.ASR, at("14:10"), isTest = true), app.alerts.plan.value.first())
    }

    @Test
    fun top() = roundScreenshots("test-top") { TestAlertScreen() }

    @Test
    fun withoutPermission() {
        app.shownNotifications().setNotificationsEnabled(false)
        roundScreenshots("test-warning") { TestAlertScreen() }
    }

    @Test
    fun buttons() = roundScreenshots("test-buttons") { TestAlertScreen(rememberTransformingLazyColumnState(4)) }

    @Test
    fun log() {
        val log = app.alerts.log
        log.addMissed(Alert(AlertKind.ATHAN, PrayerId.FAJR, at("06:57")))
        log.add(Alert(AlertKind.REMINDER, PrayerId.DUHR, at("13:01"), at("12:51")), AlertResult.VIBRATED, at("12:51:01"))
        log.add(Alert(AlertKind.ATHAN, PrayerId.DUHR, at("13:01"), isTest = true), AlertResult.NOTIFICATION, at("13:03"))
        roundScreenshots("test-next") { TestAlertScreen(rememberTransformingLazyColumnState(7)) }
        roundScreenshots("test-log") { TestAlertScreen(rememberTransformingLazyColumnState(9)) }
    }
}

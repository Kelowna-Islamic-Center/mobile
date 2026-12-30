package com.kelownamasjid.wear.ui

import android.Manifest
import android.app.AlarmManager
import android.content.Intent
import android.os.Looper
import androidx.activity.compose.setContent
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.wear.compose.foundation.LocalAmbientModeManager
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.AlarmReceiver
import com.kelownamasjid.wear.alerts.Alert
import com.kelownamasjid.wear.alerts.AlertKind
import com.kelownamasjid.wear.alerts.AlertService
import com.kelownamasjid.wear.alerts.FullScreenNotificationManager
import com.kelownamasjid.wear.alerts.DEC_30
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.day
import com.kelownamasjid.wear.alerts.pauseUntil
import com.kelownamasjid.wear.alerts.deliver
import com.kelownamasjid.wear.alerts.shownNotifications
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.FakeServer
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.Pause
import com.kelownamasjid.wear.data.PrayerTimesStore
import com.kelownamasjid.wear.data.SavedDay
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.data.deviceProtectedPreferences
import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.main.MainScreen
import java.time.Instant
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager

/** Uses the whole app the way a person does. */
@RunWith(RobolectricTestRunner::class)
@Config(shadows = [FullScreenNotificationManager::class], qualifiers = "en-w225dp-h225dp-small-notlong-round-watch-xhdpi")
class MainActivityTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    @get:Rule
    val server = FakeServer()

    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private var now: Instant = at("13:55")
    private lateinit var scenario: ActivityScenario<MainActivity>

    @Before
    fun setUp() {
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        FullScreenNotificationManager.isAllowed = true
        app.useWinterTimes { now }
    }

    @After
    fun tearDown() {
        if (::scenario.isInitialized) scenario.close()
    }

    private fun open() {
        scenario = ActivityScenario.launch(MainActivity::class.java)
        compose.waitForIdle()
    }

    private fun scrollTo(text: String) {
        compose.onNode(hasScrollToIndexAction()).performScrollToNode(hasText(text))
    }

    private fun tap(text: String) {
        scrollTo(text)
        compose.onNodeWithText(text).performClick()
        compose.waitForIdle()
    }

    private fun back() {
        scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        compose.waitForIdle()
    }

    private fun wait(until: () -> Boolean) = compose.waitUntil(10_000) {
        shadowOf(Looper.getMainLooper()).idle()
        until()
    }

    private fun pass(seconds: Long) {
        now = now.plusSeconds(seconds)
        compose.mainClock.advanceTimeBy(seconds * 1000)
        compose.waitForIdle()
    }

    private fun assertNext(description: String) {
        compose.onNode(hasContentDescription(description, substring = true)).assertExists()
    }

    private val settings get() = app.appData.settings.current

    @Test
    fun `counts down and moves on to the next prayer by itself`() {
        now = at("15:16")
        open()
        assertNext("Asr in 3 minutes, at 3:19 PM")
        pass(60)
        assertNext("Asr in 2 minutes, at 3:19 PM")
        pass(60)
        assertNext("Asr in 1 minute, at 3:19 PM")
        pass(1)
        assertNext("Asr in 59 seconds, at 3:19 PM")
        repeat(59) { pass(1) }
        assertNext("Maghrib in 1 hour and 46 minutes, at 5:05 PM")
    }

    @Test
    fun `stands still in the background and is right on return`() {
        open()
        scenario.moveToState(Lifecycle.State.CREATED)
        now = at("20:00")
        scenario.moveToState(Lifecycle.State.RESUMED)
        compose.waitForIdle()
        assertNext("Fajr in 10 hours and 57 minutes, at 6:57 AM")
    }

    @Test
    fun `right again after a pause, without a stop`() {
        open()
        scenario.moveToState(Lifecycle.State.STARTED)
        now = at("20:00")
        scenario.moveToState(Lifecycle.State.RESUMED)
        compose.waitForIdle()
        assertNext("Fajr in 10 hours and 57 minutes, at 6:57 AM")
    }

    @Test
    fun `follows the clock of the watch although its own wait stands still`() {
        open()
        for ((action, time, left) in listOf(
            Triple(Intent.ACTION_TIME_TICK, "13:56", "1 hour and 23 minutes"),
            Triple(Intent.ACTION_TIME_CHANGED, "14:19", "1 hour"),
            Triple(Intent.ACTION_TIMEZONE_CHANGED, "14:20", "59 minutes"),
        )) {
            now = at(time)
            app.sendBroadcast(Intent(action))
            shadowOf(Looper.getMainLooper()).idle()
            compose.waitForIdle()
            assertNext("Asr in $left, at 3:19 PM")
        }
    }

    @Test
    fun `dimmed it counts whole minutes with the ticks of the watch`() {
        now = at("15:17")
        open()
        val ambient = FakeAmbientMode()
        scenario.onActivity { activity ->
            activity.setContent {
                CompositionLocalProvider(LocalAmbientModeManager provides ambient) { MainScreen(openPage = {}) }
            }
        }
        now = at("15:18:18")
        compose.runOnIdle { ambient.isDimmed = true }
        assertNext("Asr in 1 minute, at 3:19 PM")
        now = at("15:19:01")
        compose.runOnIdle { ambient.tick() }
        assertNext("Maghrib in 1 hour and 46 minutes, at 5:05 PM")
        now = at("17:04:30")
        compose.runOnIdle { ambient.tick() }
        assertNext("Maghrib in 1 minute, at 5:05 PM")
        now = at("17:04:40")
        compose.runOnIdle { ambient.isDimmed = false }
        assertNext("Maghrib in 20 seconds, at 5:05 PM")
    }

    @Test
    fun `switches save at once`() {
        open()
        tap("Athan")
        scrollTo("Asr")
        compose.onNodeWithText("Asr").assertIsOn().assertHeightIsAtLeast(48.dp).performClick().assertIsOff()
        assertEquals(ATHAN_PRAYERS.toSet() - PrayerId.ASR, settings.athans)
        back()
        scrollTo("On for 4 prayers")

        tap("Reminder")
        tap("Jumuah")
        compose.onNodeWithText("Off").assertIsSelected()
        tap("45 minutes")
        compose.onNodeWithText("45 minutes").assertIsSelected()
        assertEquals(setOf(PrayerId.JUMUAH), settings.reminders)
        assertEquals(45, settings.minutesBefore(PrayerId.JUMUAH))
        back()
        scrollTo("45 minutes before")
        back()
        scrollTo("On for 1 prayer")
    }

    @Test
    fun `pauses the alerts and resumes them, and the line on the main screen goes away by itself`() {
        val line = "Alerts paused until 2:55 PM"
        open()
        tap("Pause alerts")
        tap("1 hour")
        assertEquals(Pause(at("13:55"), at("14:55")), settings.pause)
        scrollTo("Until 2:55 PM")
        compose.onNode(hasScrollToIndexAction()).performScrollToIndex(0)
        compose.onNodeWithContentDescription(line).assertHeightIsAtLeast(48.dp).performClick()
        compose.waitForIdle()
        tap("Resume now")
        compose.onNodeWithContentDescription(line).assertDoesNotExist()
        assertEquals(null, settings.pause)

        compose.runOnIdle { app.appData.settings.update { it.copy(pause = pauseUntil(at("14:55"))) } }
        compose.waitForIdle()
        now = at("14:54:59")
        app.sendBroadcast(Intent(Intent.ACTION_TIME_TICK))
        shadowOf(Looper.getMainLooper()).idle()
        compose.onNodeWithContentDescription(line).assertExists()
        pass(1)
        compose.onNodeWithContentDescription(line).assertDoesNotExist()
    }

    @Test
    fun `the warning about old times shows at once and goes away after an update`() {
        val old = SavedDay(day(DEC_30.minusDays(2)), CalculationMethod.HANAFI)
        PrayerTimesStore(app).save(old, old.copy(day = day(DEC_30.minusDays(1))))
        server.answer = { 500 to "" }
        app.useData(AppData(app, server.api()) { now })
        open()
        wait { !app.appData.prayerTimes.isUpdating.value }
        compose.waitForIdle()
        assertNext("Asr in 1 hour and 24 minutes, at 3:19 PM. Times from 29 Dec. Connect to the internet. 21 Rajab")
        server.answer = server::usualAnswer
        scenario.moveToState(Lifecycle.State.CREATED)
        scenario.moveToState(Lifecycle.State.RESUMED)
        wait { !app.appData.prayerTimes.needsUpdate() }
        compose.waitForIdle()
        assertNext("Asr in 3 hours and 5 minutes, at 5:00 PM. 21 Rajab")
    }

    @Test
    fun `the iftar and Hijri settings change the main screen`() {
        open()
        tap("Iftar countdown")
        tap("Always")
        back()
        tap("Hijri date")
        tap("1 day later")
        back()
        compose.onNode(hasScrollToIndexAction()).performScrollToIndex(0)
        assertNext("Asr in 1 hour and 24 minutes, at 3:19 PM. Iftar in 3 hours and 10 minutes. 22 Rajab")
        now = at("15:19")
        app.sendBroadcast(Intent(Intent.ACTION_TIME_TICK))
        shadowOf(Looper.getMainLooper()).idle()
        compose.waitForIdle()
        assertNext("Maghrib in 1 hour and 46 minutes, Iftar at 5:05 PM. 22 Rajab")
        now = at("17:05")
        app.sendBroadcast(Intent(Intent.ACTION_TIME_TICK))
        shadowOf(Looper.getMainLooper()).idle()
        compose.waitForIdle()
        assertNext("Isha in 1 hour and 39 minutes, at 6:44 PM. 23 Rajab")
    }

    @Test
    fun `the alert type is one of two`() {
        open()
        tap("Alert type")
        tap("Sound")
        assertEquals(AlertType.SOUND, settings.alertType)
        compose.onNodeWithText("Vibrate").assertIsNotSelected()
        back()
        compose.onNode(hasText("Alert type") and hasText("Sound")).assertIsDisplayed()
    }

    @Test
    fun `the language changes at once and the page stays open`() {
        open()
        tap("Language")
        tap("العربية")
        assertEquals(Language.ARABIC, settings.language)
        scrollTo("اللغة")
        val choice = compose.onNodeWithText("English").fetchSemanticsNode()
        assertEquals("right to left", LayoutDirection.Rtl, choice.layoutInfo.layoutDirection)
        tap("English")
        scrollTo("Language")
        assertEquals(Language.ENGLISH, settings.language)
    }

    @Test
    fun `another calculation downloads at once`() {
        app.useData(AppData(app, server.api()) { now })
        open()
        tap("Calculation")
        tap("Hanbali")
        wait { !app.appData.prayerTimes.needsUpdate() }
        assertEquals(CalculationMethod.HANBALI, settings.calculationMethod)
        assertTrue(server.requests.any { "method=hanbali" in it })
        wait { compose.onAllNodes(hasText("Only changes the time of Asr")).fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun `without a connection another calculation keeps the times and says so`() {
        open()
        tap("Calculation")
        tap("Hanbali")
        wait { !app.appData.prayerTimes.isUpdating.value }
        scrollTo("Connect to the internet")
        back()
        scrollTo("Asr is still Hanafi\nConnect to the internet")
        scrollTo("3:19 PM")
    }

    @Test
    fun `without times it can be tried again`() {
        app.createDeviceProtectedStorageContext().getSharedPreferences("prayer_times", 0).edit().clear().commit()
        server.answer = { 500 to "" }
        app.useData(AppData(app, server.api()) { now })
        open()
        wait { compose.onAllNodes(hasText("Try again")).fetchSemanticsNodes().isNotEmpty() }
        server.answer = server::usualAnswer
        compose.onNodeWithText("Try again").assertHeightIsAtLeast(48.dp).performClick()
        wait { app.appData.prayerTimes.days.value.isNotEmpty() }
        compose.waitForIdle()
        assertNext("Asr in 3 hours and 5 minutes, at 5:00 PM")
    }

    @Test
    fun `an alert shows over any page, and the page comes back`() {
        open()
        tap("Alert type")
        val service = Robolectric.buildService(AlertService::class.java).create()
        AlertService.start(app, Alert(AlertKind.ATHAN, PrayerId.ASR, at("15:19")))
        service.get().onStartCommand(shadowOf(app).nextStartedService, 0, 1)
        compose.onNodeWithText("Time for athan").assertIsDisplayed()
        compose.onNodeWithText("Vibrate").assertDoesNotExist()
        compose.onNodeWithText("Stop").performClick()
        compose.onNodeWithText("Vibrate").assertIsDisplayed()
        back()
        compose.onNodeWithText("Alert type").assertIsDisplayed()
        service.destroy()
    }

    @Test
    fun `sets lost alarms again when Android brings the app back, without asking for notifications again`() {
        open()
        assertEquals(Manifest.permission.POST_NOTIFICATIONS, requestedPermission())
        val alarmManager = app.getSystemService(AlarmManager::class.java)
        shadowOf(alarmManager).scheduledAlarms.toList().forEach { alarmManager.cancel(it.operation!!) }
        app.deviceProtectedPreferences("alert_plan").edit().clear().commit()
        assertEquals(emptyList<Instant>(), alertTimes())

        scenario.recreate()
        assertEquals(listOf(at("15:19"), at("17:05")), alertTimes().take(2))
        assertEquals(null, requestedPermission())
    }

    @Test
    fun `bringing the app back disturbs neither a due nor a running alert`() {
        open()
        now = at("15:19:02")
        scenario.recreate()
        assertEquals("the due alarm is still set", at("15:19"), alertTimes().first())
        assertEquals("only an alarm starts it", null, shadowOf(app).nextStartedService)

        app.deliver(Intent(app, AlarmReceiver::class.java))
        val service = Robolectric.buildService(AlertService::class.java).create()
        service.get().onStartCommand(shadowOf(app).nextStartedService, 0, 1)
        scenario.recreate()
        compose.onNodeWithText("Time for athan").assertIsDisplayed()
        assertEquals(PrayerId.ASR, AlertService.running.value?.alert?.prayer)
        assertEquals("doesn't come twice", null, shadowOf(app).nextStartedService)
        assertEquals(at("17:05"), alertTimes().first())
        service.destroy()
    }

    private fun alertTimes(): List<Instant> = shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms
        .filter { it.alarmClockInfo != null }
        .map { Instant.ofEpochMilli(it.triggerAtMs) }
        .sorted()

    private fun requestedPermission(): String? {
        var permission: String? = null
        scenario.onActivity { permission = shadowOf(it).lastRequestedPermission?.requestedPermissions?.single() }
        return permission
    }

    @Test
    fun `a missing permission shows below the times while an alert is on`() {
        app.shownNotifications().setNotificationsEnabled(false)
        open()
        val warning = "Notifications are off. Alerts may not show."
        scrollTo(warning)
        compose.runOnIdle { app.appData.settings.update { it.copy(athans = emptySet()) } }
        compose.waitForIdle()
        compose.onNodeWithText(warning).assertDoesNotExist()
    }
}

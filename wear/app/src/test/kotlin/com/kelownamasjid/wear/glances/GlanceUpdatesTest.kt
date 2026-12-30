package com.kelownamasjid.wear.glances

import android.app.AlarmManager
import android.app.Application
import android.content.ComponentName
import android.content.Intent
import android.os.UserManager
import android.provider.Settings
import androidx.work.testing.WorkManagerTestInitHelper
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.AlarmReceiver
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.deliver
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.complication.AthanCountdownService
import com.kelownamasjid.wear.complication.NextAthanService
import com.kelownamasjid.wear.complication.PastAthanService
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.FakeServer
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.time.PrayerId
import java.time.Duration
import java.time.Instant
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

private const val COUNTDOWN = "countdown"
private const val PAST = "past"
private const val NEXT = "next"
private const val TILE = "tile"

@RunWith(RobolectricTestRunner::class)
class GlanceUpdatesTest {
    @get:Rule
    val server = FakeServer()

    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private var now = at("15:00")

    @Before
    fun setUp() {
        WorkManagerTestInitHelper.initializeTestWorkManager(app)
        app.useWinterTimes { now }
        app.data.settings.update { it.copy(athans = emptySet()) }
        requests()
    }

    /** What was asked for since the last call, read from the broadcasts of the libraries. */
    private fun requests(): List<String> {
        val shadow = shadowOf(app as Application)
        val requests = shadow.broadcastIntents.mapNotNull { intent ->
            when (intent.action) {
                "androidx.wear.tiles.action.REQUEST_TILE_UPDATE" -> TILE
                "android.support.wearable.complications.ACTION_REQUEST_UPDATE_ALL" -> {
                    val extra = "android.support.wearable.complications.EXTRA_PROVIDER_COMPONENT"
                    when (intent.getParcelableExtra(extra, ComponentName::class.java)?.className) {
                        PastAthanService::class.java.name -> PAST
                        NextAthanService::class.java.name -> NEXT
                        AthanCountdownService::class.java.name -> COUNTDOWN
                        else -> "unknown"
                    }
                }
                else -> null
            }
        }
        shadow.clearBroadcastIntents()
        return requests.sorted()
    }

    private val all = listOf(COUNTDOWN, NEXT, PAST, TILE)

    private fun alarmArrives(time: String) {
        now = at(time)
        app.deliver(Intent(app, AlarmReceiver::class.java))
    }

    @Test
    fun `asks for all at every athan, even if all alerts are off`() {
        for (time in listOf("15:19", "17:05", "18:44", "2026-12-31T06:57")) {
            alarmArrives(time)
            assertEquals(time, all, requests())
        }
    }

    @Test
    fun `asks for all at the athan too if its alarm arrived a little early, with and without an alert`() {
        for ((athans, early) in listOf(emptySet<PrayerId>() to "15:18:59.991", setOf(PrayerId.MAGHRIB) to "17:04:59.991")) {
            app.data.settings.update { it.copy(athans = athans) }
            alarmArrives(early)
            assertEquals("not yet", emptyList<String>(), requests())
            now = shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms
                .minOf { Instant.ofEpochMilli(it.triggerAtMs) }
            app.deliver(Intent(app, AlarmReceiver::class.java))
            assertEquals(all, requests())
            assertEquals(Duration.ofMillis(9), Duration.between(at(early), now))
        }
    }

    @Test
    fun `asks for nothing if nothing changed, such as at a reminder`() {
        app.data.settings.update { it.copy(alertType = AlertType.SOUND).withReminder(PrayerId.FAJR, 5) }
        alarmArrives("15:09")
        assertEquals(emptyList<String>(), requests())
    }

    @Test
    fun `asks for the tile when the method changes, because it then warns`() {
        app.data.settings.update { it.copy(calculationMethod = CalculationMethod.HANBALI) }
        assertEquals(listOf(TILE), requests())
    }

    @Test
    fun `on Fridays the tile changes at Jumuah and the complications at Duhr`() {
        alarmArrives("2027-01-01T06:57")
        requests()
        alarmArrives("2027-01-01T13:01")
        assertEquals(listOf(COUNTDOWN, NEXT, PAST), requests())
        alarmArrives("2027-01-01T13:30")
        assertEquals(listOf(TILE), requests())
    }

    @Test
    fun `asks after new times and another language`() {
        app.data.settings.update { it.copy(language = Language.ARABIC) }
        assertEquals(all, requests())

        // Both days have the same times, so the second update brings nothing new
        server.answer = { 200 to server.athanTimes(fajr = "04:00 AM") }
        app.useData(AppData(app, server.api()) { now })
        runBlocking { app.data.prayerTimes.update() }
        assertEquals(all, requests())
        runBlocking { app.data.prayerTimes.update() }
        assertEquals("the same times again", emptyList<String>(), requests())
    }

    @Test
    fun `asks when the watch changes its clock, its 24 hours setting or its language`() {
        now = at("12:00")
        app.deliver(Intent(Intent.ACTION_TIME_CHANGED))
        assertEquals("clock", all, requests())
        Settings.System.putString(app.contentResolver, Settings.System.TIME_12_24, "24")
        app.deliver(Intent(Intent.ACTION_TIME_CHANGED))
        assertEquals("24 hours", all, requests())
        RuntimeEnvironment.setQualifiers("+ar")
        app.deliver(Intent(Intent.ACTION_LOCALE_CHANGED))
        assertEquals("language", all, requests())
    }

    @Test
    fun `asks again when the watch is unlocked after a restart`() {
        val users = shadowOf(app.getSystemService(UserManager::class.java))
        users.setUserUnlocked(false)
        app.deliver(Intent(Intent.ACTION_LOCKED_BOOT_COMPLETED))
        assertEquals(all, requests())
        users.setUserUnlocked(true)
        app.deliver(Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals(all, requests())
    }
}

package com.kelownamasjid.wear.ui.alert

import android.os.Looper
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.Alert
import com.kelownamasjid.wear.alerts.AlertKind
import com.kelownamasjid.wear.alerts.AlertService
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.MainActivity
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class AlertActivityTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private val service = Robolectric.buildService(AlertService::class.java)
    private var startId = 0

    @Before
    fun setUp() {
        app.useWinterTimes { at("15:19") }
        service.create()
    }

    @After
    fun tearDown() {
        service.destroy()
    }

    private fun startAlert(prayer: PrayerId = PrayerId.ASR) {
        AlertService.start(app, Alert(AlertKind.ATHAN, prayer, at("15:19")))
        service.get().onStartCommand(shadowOf(app).nextStartedService, 0, ++startId)
        idle()
    }

    private fun idle() = shadowOf(Looper.getMainLooper()).idle()
    private fun runningPrayer() = AlertService.running.value?.alert?.prayer

    @Test
    fun `back stops the alert`() {
        startAlert()
        val activity = Robolectric.buildActivity(AlertActivity::class.java).setup()
        activity.get().onBackPressedDispatcher.onBackPressed()
        assertTrue(activity.get().isFinishing)
        activity.pause()
        assertNull(runningPrayer())
    }

    @Test
    fun `closes itself when the alert ends, and not when another replaces it`() {
        startAlert()
        val activity = Robolectric.buildActivity(AlertActivity::class.java).setup()
        startAlert(PrayerId.MAGHRIB)
        assertFalse(activity.get().isFinishing)
        AlertService.stop()
        idle()
        assertTrue(activity.get().isFinishing)

        startAlert(PrayerId.ISHA)
        activity.pause()
        assertEquals("the next alert goes on", PrayerId.ISHA, runningPrayer())
    }

    @Test
    fun `closes at once if the alert is already over`() {
        val activity = Robolectric.buildActivity(AlertActivity::class.java).setup()
        assertTrue(activity.get().isFinishing)
    }

    @Test
    fun `in the app, back stops the alert and stays in the app`() {
        val activity = Robolectric.buildActivity(MainActivity::class.java).setup()
        startAlert()
        activity.get().onBackPressedDispatcher.onBackPressed()
        assertNull(runningPrayer())
        assertFalse(activity.get().isFinishing)
        activity.pause().stop().destroy()
    }
}

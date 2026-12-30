package com.kelownamasjid.wear.data

import android.os.UserManager
import androidx.work.ListenableWorker.Result
import androidx.work.NetworkType
import androidx.work.WorkManager
import androidx.work.testing.TestListenableWorkerBuilder
import androidx.work.testing.WorkManagerTestInitHelper
import com.kelownamasjid.wear.PrayerTimesApp
import java.time.Instant
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class BackgroundUpdateTest {
    @get:Rule
    val server = FakeServer()

    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp

    @Before
    fun setUp() {
        // A new WorkManager without work, otherwise all tests share one
        WorkManagerTestInitHelper.initializeTestWorkManager(app)
    }

    private fun work(name: String) = WorkManager.getInstance(app).getWorkInfosForUniqueWork(name).get(5, TimeUnit.SECONDS)
    private fun requested() = work(BackgroundUpdate.NOW)

    private fun setUnlocked(isUnlocked: Boolean) =
        shadowOf(app.getSystemService(UserManager::class.java)).setUserUnlocked(isUnlocked)

    private fun useFakeServer(now: String = "2026-06-02T19:00:00Z") {
        app.data = AppData(app, server.api()) { Instant.parse(now) }
    }

    private fun runWorker() = runBlocking { TestListenableWorkerBuilder<UpdateWorker>(app).build().doWork() }

    @Test
    fun `is scheduled every 8 hours when the app starts`() {
        app.onCreate()
        val work = work(BackgroundUpdate.PERIODIC).single()
        assertEquals(TimeUnit.HOURS.toMillis(8), work.periodicityInfo?.repeatIntervalMillis)
        assertEquals(NetworkType.CONNECTED, work.constraints.requiredNetworkType)
    }

    @Test
    fun `can be requested if necessary, once at a time`() {
        useFakeServer()
        BackgroundUpdate.requestNow(app)
        BackgroundUpdate.requestNow(app)
        assertEquals(NetworkType.CONNECTED, requested().single().constraints.requiredNetworkType)
    }

    @Test
    fun `is not requested when the times are up to date`() {
        useFakeServer()
        assertEquals(Result.success(), runWorker())
        BackgroundUpdate.requestNow(app)
        assertTrue(requested().isEmpty())
    }

    @Test
    fun `doesn't request itself again before the server's new day in winter`() {
        useFakeServer(now = "2026-12-30T07:30:00Z")
        app.data.onDataChanged { BackgroundUpdate.requestNow(app) }
        assertEquals(Result.success(), runWorker())
        assertTrue(requested().isEmpty())
        assertEquals(2, server.requests.size)
    }

    @Test
    fun `is requested when the calculation method changes`() {
        app.data.settings.update { it.copy(calculationMethod = CalculationMethod.HANBALI) }
        assertEquals(1, requested().size)
    }

    @Test
    fun `is left alone while the watch is locked`() {
        setUnlocked(false)
        app.onCreate()
        BackgroundUpdate.requestNow(app)
        app.data.settings.update { it.copy(calculationMethod = CalculationMethod.HANBALI) }
        setUnlocked(true)
        assertTrue(work(BackgroundUpdate.PERIODIC).isEmpty())
        assertTrue(requested().isEmpty())
    }

    @Test
    fun `saves the times and tells the listeners`() {
        useFakeServer()
        var daysWhenTold = 0
        app.data.onDataChanged { daysWhenTold = app.data.prayerTimes.days.value.size }
        assertEquals(Result.success(), runWorker())
        assertEquals(2, daysWhenTold)
        assertFalse(app.data.prayerTimes.needsUpdate())
    }

    @Test
    fun `tries again later after a failure`() {
        useFakeServer()
        server.answer = { 500 to "" }
        assertEquals(Result.retry(), runWorker())
    }
}

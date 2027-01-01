package com.kelownamasjid.wear.alerts

import android.app.AlarmManager
import android.app.Notification
import android.app.Application
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.os.UserManager
import androidx.work.testing.WorkManagerTestInitHelper
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.PauseLength
import com.kelownamasjid.wear.data.deviceProtectedPreferences
import com.kelownamasjid.wear.time.KelownaTime
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerId.ASR
import com.kelownamasjid.wear.time.PrayerId.DUHR
import com.kelownamasjid.wear.time.PrayerId.JUMUAH
import com.kelownamasjid.wear.time.PrayerId.MAGHRIB
import com.kelownamasjid.wear.ui.MainActivity
import java.time.Duration
import java.time.Instant
import java.time.LocalTime
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowAlarmManager

@RunWith(RobolectricTestRunner::class)
class AlertSchedulerTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private val alarmManager = shadowOf(app.getSystemService(AlarmManager::class.java))
    private var now = at("15:00")

    @Before
    fun setUp() {
        WorkManagerTestInitHelper.initializeTestWorkManager(app)
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        app.useWinterTimes { now }
        app.alerts.replan()
    }

    private fun alarms() = alarmManager.scheduledAlarms.sortedBy { it.triggerAtMs }
    private fun alarmTimes() = alarms().map { Instant.ofEpochMilli(it.triggerAtMs) }
    private fun clockTimes() = alarms().filter { it.alarmClockInfo != null }.map { Instant.ofEpochMilli(it.triggerAtMs) }

    private fun startedAlerts() = generateSequence { shadowOf(app as Application).nextStartedService }
        .map { Alert.fromJson(JSONObject(it.getStringExtra("alert")!!))!! }
        .toList()

    private fun alarmArrives(time: String) {
        now = at(time)
        app.deliver(Intent(app, AlarmReceiver::class.java))
    }

    private fun system(action: String) = app.deliver(Intent(action))

    /** Like a restart: Android has dropped the alarms, and the app reads its storage again. */
    private fun restart(time: String) {
        alarms().forEach { it.operation?.let(app.getSystemService(AlarmManager::class.java)::cancel) }
        now = at(time)
        app.onCreate()
        app.useWinterTimes { now }
    }

    @Test
    fun `sets an alarm clock for every alert, and a plain exact alarm for the other prayers`() {
        app.data.settings.update { it.copy(athans = setOf(ASR)) }
        assertEquals(listOf("15:19", "2026-12-31T15:19").map(::at), clockTimes())
        assertEquals(
            listOf("15:19", "17:05", "18:44", "2026-12-31T06:57", "2026-12-31T13:01").map(::at),
            alarmTimes().take(5),
        )
        assertTrue(alarms().all { it.type == AlarmManager.RTC_WAKEUP && it.isAllowWhileIdle })
        assertTrue("exact", alarms().all { it.windowLengthMs == 0L })
        val shown = shadowOf(alarms().first().alarmClockInfo!!.showIntent).savedIntent
        assertEquals(MainActivity::class.java.name, shown.component?.className)
    }

    @Test
    fun `a settings change leaves no old alarms behind`() {
        app.data.settings.update { it.withReminder(ASR, 15).withReminder(MAGHRIB, 15) }
        val withReminders = alarms().size
        app.data.settings.update { it.copy(reminders = emptySet(), athans = setOf(MAGHRIB)) }
        assertEquals(listOf("17:05", "2026-12-31T17:05").map(::at), clockTimes())
        assertEquals(withReminders - 4, alarms().size)

        app.saveTimes(mapOf(MAGHRIB to "17:06"))
        app.useData(AppData(app) { now })
        app.alerts.replan()
        assertEquals(listOf("17:06", "2026-12-31T17:06").map(::at), alarmTimes())
    }

    @Test
    fun `planning twice changes nothing`() {
        val before = alarmTimes()
        app.alerts.replan()
        assertEquals(before, alarmTimes())
        assertTrue(startedAlerts().isEmpty())
    }

    @Test
    fun `an alarm starts its alert once and plans the next`() {
        alarmArrives("15:19")
        alarmArrives("15:19")
        assertEquals(listOf(Alert(AlertKind.ATHAN, ASR, at("15:19"))), startedAlerts())
        assertEquals(at("17:05"), alarmTimes().first())
        assertEquals(at("17:05"), app.alerts.plan.value.first().trigger)
    }

    @Test
    fun `an alarm of a prayer without an alert starts nothing`() {
        app.data.settings.update { it.copy(athans = emptySet()) }
        alarmArrives("15:19")
        assertTrue(startedAlerts().isEmpty())
        assertEquals(at("17:05"), alarmTimes().first())
    }

    @Test
    fun `an alert can be up to 10 minutes late`() {
        alarmArrives("15:28")
        assertEquals(ASR, startedAlerts().single().prayer)
        alarmArrives("17:16")
        assertTrue(startedAlerts().isEmpty())
        val missed = app.alerts.log.entries.value.single()
        assertEquals(MAGHRIB to AlertResult.MISSED, missed.alert.prayer to missed.result)
    }

    @Test
    fun `starts only the latest of several, and the athan before a reminder at the same time`() {
        app.data.settings.update { it.copy(reminders = setOf(ASR)) }
        alarmArrives("15:19:30")
        assertEquals(AlertKind.ATHAN, startedAlerts().single().kind)

        app.saveTimes(WINTER_TIMES + mapOf(MAGHRIB to "17:05", PrayerId.ISHA to "17:15"))
        app.useData(AppData(app) { now })
        app.data.settings.update { it.copy(reminders = setOf(PrayerId.ISHA)) }
        alarmArrives("17:05")
        assertEquals(Alert(AlertKind.ATHAN, MAGHRIB, at("17:05")), startedAlerts().single())
    }

    @Test
    fun `a reminder doesn't start after its athan`() {
        app.data.settings.update { it.copy(athans = emptySet()).withReminder(ASR, 5) }
        alarmArrives("15:20")
        assertTrue(startedAlerts().isEmpty())
    }

    @Test
    fun `a change just before a late alarm arrives keeps its alert and its alarm`() {
        now = at("15:19:02")
        app.data.settings.update { it.copy(alertType = AlertType.SOUND).withReminder(ASR, 20) }
        assertTrue(startedAlerts().isEmpty())
        assertEquals(at("15:19"), clockTimes().first())
        alarmArrives("15:19:03")
        assertEquals(ASR, startedAlerts().single().prayer)
    }

    @Test
    fun `a reminder that would have been due already is not made up for`() {
        now = at("15:15")
        app.data.settings.update { it.copy(reminders = setOf(ASR)) }
        alarmArrives("15:15:30")
        assertTrue(startedAlerts().isEmpty())
    }

    @Test
    fun `sets the alarms again after a restart, an update and other changes of the system`() {
        for (action in listOf(
            Intent.ACTION_LOCKED_BOOT_COMPLETED, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED,
        )) {
            restart("15:00")
            assertTrue(action, alarms().isEmpty())
            system(action)
            assertEquals(action, at("15:19"), clockTimes().first())
        }
    }

    @Test
    fun `an alert that was due during a restart still comes`() {
        restart("15:22")
        system(Intent.ACTION_LOCKED_BOOT_COMPLETED)
        assertEquals("arrives at once", at("15:19"), clockTimes().first())
        alarmArrives("15:22:05")
        system(Intent.ACTION_BOOT_COMPLETED)
        assertEquals(ASR, startedAlerts().single().prayer)
        assertEquals(at("17:05"), clockTimes().first())
    }

    @Test
    fun `is ready before the watch is unlocked`() {
        shadowOf(app.getSystemService(UserManager::class.java)).setUserUnlocked(false)
        restart("15:00")
        system(Intent.ACTION_LOCKED_BOOT_COMPLETED)
        alarmArrives("15:19")
        assertEquals(ASR, startedAlerts().single().prayer)
        assertTrue("only device-protected storage works then", app.deviceProtectedPreferences("alert_plan").contains("plan"))
    }

    @Test
    fun `a clock that is set back plans again, but doesn't repeat an athan after a small correction`() {
        alarmArrives("15:19")
        startedAlerts()
        now = at("15:18:58")
        system(Intent.ACTION_TIME_CHANGED)
        assertEquals(at("17:05"), clockTimes().first())
        now = at("12:00")
        system(Intent.ACTION_TIME_CHANGED)
        assertEquals(at("13:01"), clockTimes().first())
        assertEquals(at("15:19"), clockTimes()[1])
    }

    @Test
    fun `a clock that is set far ahead skips what is over`() {
        now = at("2026-12-31T12:00")
        system(Intent.ACTION_TIME_CHANGED)
        assertEquals(at("2026-12-31T13:01"), alarmTimes().first())
        alarmArrives("2026-12-31T13:01")
        assertEquals(DUHR, startedAlerts().single().prayer)
    }

    @Test
    fun `an update of the times doesn't repeat an athan that just was`() {
        alarmArrives("15:19")
        startedAlerts()
        app.saveTimes(WINTER_TIMES + (ASR to "15:21"))
        app.useData(AppData(app) { now })
        app.alerts.replan()
        assertEquals(at("17:05"), clockTimes().first())
        assertEquals(at("2026-12-31T15:21"), app.alerts.plan.value.first { it.prayer == ASR }.trigger)
    }

    @Test
    fun `without exact alarms it sets others`() {
        ShadowAlarmManager.setCanScheduleExactAlarms(false)
        app.alerts.replan()
        assertTrue(clockTimes().isEmpty())
        assertEquals(at("15:19"), alarmTimes().first())
        assertTrue(alarms().all { it.isAllowWhileIdle })
    }

    @Test
    fun `shows a notification if Android refuses to start the alert`() {
        val refusing = object : ContextWrapper(app) {
            override fun getApplicationContext(): Context = app
            override fun startForegroundService(service: Intent) = throw IllegalStateException("refused")
        }
        now = at("15:19")
        AlertScheduler(refusing).onAlarm()
        val notification = app.shownNotifications().getNotification(AlertNotifications.REFUSED_ID)
        assertNotNull(notification)
        assertNull("the alert screen would close at once", notification.fullScreenIntent)
        val channel = app.shownNotifications().notificationChannels.first { it.id == notification.channelId }
        assertTrue(channel.shouldVibrate())
        assertEquals(AlertResult.NOTIFICATION, app.alerts.log.entries.value.single().result)
    }

    @Test
    fun `a test alert is a real alarm that survives planning again and a restart`() {
        app.alerts.addTest(ASR, Duration.ofMinutes(1))
        app.data.settings.update { it.copy(athans = emptySet()) }
        assertEquals(listOf(at("15:01")), clockTimes())
        restart("15:00:30")
        system(Intent.ACTION_BOOT_COMPLETED)
        assertEquals(listOf(at("15:01")), clockTimes())
        alarmArrives("15:01")
        assertEquals(Alert(AlertKind.ATHAN, ASR, at("15:01"), isTest = true), startedAlerts().single())
        assertTrue(clockTimes().isEmpty())
    }

    @Test
    fun `a test just before an athan doesn't replace it`() {
        now = at("15:10")
        app.alerts.addTest(ASR, Duration.ofMinutes(1))
        alarmArrives("15:11")
        assertEquals(at("15:19"), clockTimes().first())
    }

    private fun pause(length: PauseLength?) = app.data.settings.update { it.copy(pause = length?.startingAt(now)) }

    @Test
    fun `an hour's pause leaves out the athan, and the one after it comes without opening the app`() {
        pause(PauseLength.HOUR)
        assertEquals(at("17:05"), clockTimes().first())
        assertEquals("still wakes for the times", at("15:19"), alarmTimes().first())
        alarmArrives("15:19")
        assertTrue(startedAlerts().isEmpty())
        alarmArrives("17:05")
        assertEquals(MAGHRIB, startedAlerts().single().prayer)
        assertTrue("left out isn't missed", app.alerts.log.entries.value.isEmpty())
    }

    @Test
    fun `after a week's pause the alerts come back by themselves, also after a restart that isn't unlocked`() {
        pause(PauseLength.WEEK)
        assertTrue(clockTimes().isEmpty())
        shadowOf(app.getSystemService(UserManager::class.java)).setUserUnlocked(false)
        restart("2027-01-05T12:00")
        system(Intent.ACTION_LOCKED_BOOT_COMPLETED)
        assertEquals("the first after the end", at("2027-01-06T15:19"), clockTimes().first())
        // Only the alarms of the prayers bring the app back until then
        while (alarmTimes().first() < at("2027-01-06T15:19")) {
            val next = alarmTimes().first()
            now = next
            app.deliver(Intent(app, AlarmReceiver::class.java))
            assertTrue("$next", startedAlerts().isEmpty())
        }
        alarmArrives("2027-01-06T15:19")
        assertEquals(ASR, startedAlerts().single().prayer)
    }

    @Test
    fun `Resume now brings back what is still to come, not what was left out`() {
        pause(PauseLength.THREE_DAYS)
        now = at("15:20")
        pause(null)
        assertEquals(at("17:05"), clockTimes().first())
        alarmArrives("15:20:05")
        assertTrue(startedAlerts().isEmpty())
    }

    @Test
    fun `a pause also leaves out an alert that is just due, but not a test`() {
        app.alerts.addTest(ASR, Duration.ofMinutes(20))
        now = at("15:19:01")
        pause(PauseLength.HOUR)
        alarmArrives("15:19:02")
        assertTrue(startedAlerts().isEmpty())
        alarmArrives("15:20")
        assertTrue(startedAlerts().single().isTest)
    }

    @Test
    fun `a pause stays right when the clock changes`() {
        pause(PauseLength.HOUR)
        now = at("14:59:30")
        system(Intent.ACTION_TIME_CHANGED)
        assertEquals(at("17:05"), clockTimes().first())
        now = at("2026-12-20T12:00")
        system(Intent.ACTION_TIME_CHANGED)
        assertEquals("chosen while the clock was wrong", at("2026-12-20T13:01"), clockTimes().first())
    }

    @Test
    fun `an hour's pause from a clock that was 20 days ahead silences no athan`() {
        now = at("2027-01-19T14:30")
        pause(PauseLength.HOUR)
        now = at("14:30")
        system(Intent.ACTION_TIME_CHANGED)
        val missing = mutableListOf<Instant>()
        while (now < at("2027-01-22T00:00")) {
            now = alarmTimes().first()
            app.deliver(Intent(app, AlarmReceiver::class.java))
            if (startedAlerts().isEmpty() && KelownaTime.toLocal(now).toLocalTime() != LocalTime.of(13, 30)) missing += now
        }
        assertEquals(emptyList<Instant>(), missing)
    }

    /** As the version with one reminder time saved it. */
    @Test
    fun `an old plan with a reminder before Duhr on Friday becomes one for Jumuah`() {
        now = at("2027-01-01T12:00")
        val old = Alert(AlertKind.REMINDER, DUHR, at("2027-01-01T13:01"), at("2027-01-01T12:51"))
        AlertPlanStore(app).save(SavedPlan(listOf(old)))
        app.deviceProtectedPreferences("settings").edit()
            .putStringSet("reminders", setOf("DUHR")).putInt("minutesBefore", 10).commit()
        restart("2027-01-01T12:00")
        system(Intent.ACTION_MY_PACKAGE_REPLACED)
        alarmArrives("2027-01-01T12:51")
        assertTrue(startedAlerts().isEmpty())
        alarmArrives("2027-01-01T13:20")
        assertEquals(Alert(AlertKind.REMINDER, JUMUAH, at("2027-01-01T13:30"), at("2027-01-01T13:20")), startedAlerts().single())
    }

    @Test
    fun `the Duhr athan wins over the Jumuah reminder in the same minute`() {
        app.saveTimes(WINTER_TIMES + (JUMUAH to "13:31"))
        now = at("2027-01-01T12:00")
        app.useData(AppData(app) { now })
        app.data.settings.update { it.withReminder(JUMUAH, 30) }
        alarmArrives("2027-01-01T13:01")
        assertEquals(Alert(AlertKind.ATHAN, DUHR, at("2027-01-01T13:01")), startedAlerts().single())
        val shown = app.shownNotifications().getNotification(AlertNotifications.FINISHED_REMINDER_ID)
        assertEquals("Jumuah", shown.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        val logged = app.alerts.log.entries.value.first()
        assertEquals(JUMUAH to AlertResult.NOTIFICATION, logged.alert.prayer to logged.result)
    }

    @Test
    fun `an athan that is a little late still comes before a newer reminder`() {
        app.saveTimes(WINTER_TIMES + (JUMUAH to "13:32"))
        now = at("2027-01-01T12:00")
        app.useData(AppData(app) { now })
        app.data.settings.update { it.withReminder(JUMUAH, 30) }
        alarmArrives("2027-01-01T13:02:05")
        assertEquals(DUHR, startedAlerts().single().prayer)
        assertEquals(AlertResult.NOTIFICATION, app.alerts.log.entries.value.first().result)
    }

    @Test
    fun `an alarm that arrives a little early starts its alert at once, and only once`() {
        for ((time, trigger) in listOf("15:18:59.991" to "15:19", "17:04:58" to "17:05")) {
            alarmArrives(time)
            assertEquals(at(trigger), startedAlerts().single().trigger)
            assertTrue("not again", clockTimes().first() > at(trigger))
            assertEquals("wakes once more for the tile and the complications", at(trigger), alarmTimes().first())
            system(Intent.ACTION_TIME_CHANGED)
            assertTrue("nor after a change", clockTimes().first() > at(trigger))
            now = at(trigger).plusSeconds(5)
            app.deliver(Intent(app, AlarmReceiver::class.java))
            assertTrue(startedAlerts().isEmpty())
            assertTrue(alarmTimes().first() > now)
        }
    }

    @Test
    fun `an alarm that arrives more than 2 seconds early starts nothing yet`() {
        alarmArrives("15:18:57.999")
        assertTrue(startedAlerts().isEmpty())
        assertEquals(at("15:19"), clockTimes().first())
    }

    @Test
    fun `an early alarm for a reminder or a test starts it once`() {
        app.data.settings.update { it.withReminder(ASR, 10) }
        app.alerts.addTest(ASR, Duration.ofMinutes(1))
        for (time in listOf("15:00:59.991", "15:01:05")) alarmArrives(time)
        assertTrue(startedAlerts().single().isTest)
        for (time in listOf("15:08:59.991", "15:09", "15:09:05")) alarmArrives(time)
        assertEquals(Alert(AlertKind.REMINDER, ASR, at("15:19"), at("15:09")), startedAlerts().single())
        assertEquals("the athan is still to come", at("15:19"), clockTimes().first())
    }

    @Test
    fun `early, the Jumuah reminder still shows once and quietly during the Duhr athan`() {
        app.saveTimes(WINTER_TIMES + (JUMUAH to "13:31"))
        now = at("2027-01-01T12:00")
        app.useData(AppData(app) { now })
        app.data.settings.update { it.withReminder(JUMUAH, 30) }
        alarmArrives("2027-01-01T13:00:59.991")
        // The app may start again in between
        restartWithSavedTimes("2027-01-01T13:00:59.995")
        system(Intent.ACTION_TIME_CHANGED)
        assertTrue(clockTimes().first() > at("2027-01-01T13:01"))
        alarmArrives("2027-01-01T13:01:05")
        assertEquals(DUHR, startedAlerts().single().prayer)
        val logged = app.alerts.log.entries.value.filter { it.alert.trigger == at("2027-01-01T13:01") }
        assertEquals(listOf(JUMUAH to AlertResult.NOTIFICATION), logged.map { it.alert.prayer to it.result })
    }

    /** Like [restart], but keeps the times that the test has saved. */
    private fun restartWithSavedTimes(time: String) {
        now = at(time)
        app.onCreate()
        app.useData(AppData(app) { now })
    }

    @Test
    fun `an early alarm at the end of a pause starts the athan, and just before the end it doesn't`() {
        now = at("14:19")
        pause(PauseLength.HOUR)
        alarmArrives("15:18:59.991")
        assertEquals("the pause ends at 15:19", ASR, startedAlerts().single().prayer)

        now = at("16:06")
        pause(PauseLength.HOUR)
        for (time in listOf("17:04:59.991", "17:05:05", "17:06")) alarmArrives(time)
        assertTrue("the pause ends at 17:06", startedAlerts().isEmpty())
    }

    @Test
    fun `an early alarm of a prayer without an alert comes back for it`() {
        app.data.settings.update { it.copy(athans = emptySet()) }
        alarmArrives("15:18:59.991")
        assertTrue(startedAlerts().isEmpty())
        assertEquals(at("15:19"), alarmTimes().first())
    }
}

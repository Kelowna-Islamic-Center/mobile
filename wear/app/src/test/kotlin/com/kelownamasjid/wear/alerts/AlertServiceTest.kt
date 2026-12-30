package com.kelownamasjid.wear.alerts

import android.app.Application
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioManager
import android.net.Uri
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.Vibrator
import android.provider.Settings
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.alert.AlertActivity
import java.io.IOException
import java.time.Duration
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowMediaPlayer
import org.robolectric.shadows.ShadowMediaPlayer.MediaInfo
import org.robolectric.shadows.ShadowPowerManager
import org.robolectric.shadows.ShadowSettings
import org.robolectric.shadows.util.DataSource

@RunWith(RobolectricTestRunner::class)
class AlertServiceTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private val vibrator = shadowOf(app.getSystemService(Vibrator::class.java))
    private val audioManager = app.getSystemService(AudioManager::class.java)
    private val manager = app.getSystemService(NotificationManager::class.java)
    private val power = app.getSystemService(PowerManager::class.java)
    private val controller = Robolectric.buildService(AlertService::class.java)
    private val service get() = shadowOf(controller.get())
    private val players = mutableListOf<ShadowMediaPlayer>()
    private var now = at("15:19:02")
    private var startId = 0

    private val athan = Alert(AlertKind.ATHAN, PrayerId.ASR, at("15:19"))
    private val reminder = Alert(AlertKind.REMINDER, PrayerId.ASR, at("15:19"), at("15:09"))
    private val athanSound = Uri.parse("android.resource://${app.packageName}/${R.raw.athan_default}")

    @Before
    fun setUp() {
        app.useWinterTimes { now }
        ShadowMediaPlayer.setCreateListener { _, shadow -> players += shadow }
        ShadowMediaPlayer.addMediaInfo(DataSource.toDataSource(app, athanSound), MediaInfo(176_000, 0))
        ShadowMediaPlayer.addMediaInfo(
            DataSource.toDataSource(app, Settings.System.DEFAULT_NOTIFICATION_URI), MediaInfo(60_000, 0),
        )
        audioManager.setStreamVolume(AudioManager.STREAM_ALARM, 5, 0)
        controller.create()
    }

    @After
    fun tearDown() {
        // The running alert is static, the next test would see it
        controller.destroy()
    }

    /** What startForegroundService does. */
    private fun start(alert: Alert) {
        AlertService.start(app, alert)
        controller.get().onStartCommand(shadowOf(app as Application).nextStartedService, 0, ++startId)
    }

    private fun startWithSound(alert: Alert) {
        app.data.settings.update { it.copy(alertType = AlertType.SOUND) }
        start(alert)
    }

    private fun pass(seconds: Long) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(seconds))
    private fun notification(): Notification = service.lastForegroundNotification
    private fun channel(of: Notification) = manager.getNotificationChannel(of.channelId)

    /** Wear OS shows a notification at once only if it makes itself noticed. */
    private fun assertQuiet(notification: Notification) {
        assertNull(notification.fullScreenIntent)
        assertEquals(NotificationManager.IMPORTANCE_LOW, channel(notification).importance)
        assertFalse(channel(notification).shouldVibrate())
        assertEquals("Stop is still in the list", 1, notification.actions.size)
    }

    private fun assertAlerts(notification: Notification) {
        assertNotNull(notification.fullScreenIntent)
        val channel = channel(notification)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, channel.importance)
        assertTrue(channel.shouldVibrate())
        assertEquals(0, notification.flags and Notification.FLAG_ONLY_ALERT_ONCE)
        assertEquals(Notification.GROUP_ALERT_ALL, notification.groupAlertBehavior)
        assertNull(notification.group)
    }

    private fun Notification.title() = extras.getCharSequence(Notification.EXTRA_TITLE).toString()
    private fun Notification.text() = extras.getCharSequence(Notification.EXTRA_TEXT).toString()

    @Test
    fun `an athan vibrates as an alarm for 30 seconds`() {
        start(athan)
        assertArrayEquals(longArrayOf(0, 800, 400, 800, 1_000), vibrator.pattern)
        assertEquals("only the pause repeats, so that no notification can end it on Android 11", 4, vibrator.repeat)
        assertEquals(VibrationAttributes.USAGE_ALARM, (vibrator.vibrationAttributesFromLastVibration as VibrationAttributes).usage)
        pass(28)
        assertTrue("a new round every 3 seconds", vibrator.isVibrating)
        assertFalse(service.isStoppedBySelf)
        assertEquals(athan, AlertService.running.value?.alert)
        pass(2)
        assertTrue(service.isStoppedBySelf)
        assertNull(AlertService.running.value)
        pass(10)
        assertFalse(vibrator.isVibrating)
        assertTrue(players.isEmpty())
    }

    @Test
    fun `the athan plays once at the alarm volume without vibration`() {
        startWithSound(athan)
        val player = players.single()
        assertEquals(DataSource.toDataSource(app, athanSound), player.dataSource)
        assertEquals(AudioAttributes.USAGE_ALARM, player.audioAttributes.usage)
        val focus = shadowOf(audioManager).lastAudioFocusRequest.audioFocusRequest
        assertEquals(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK, focus.focusGain)
        assertFalse(vibrator.isVibrating)

        pass(175)
        assertNotNull(AlertService.running.value)
        pass(2)
        assertTrue(service.isStoppedBySelf)
        assertEquals(focus, shadowOf(audioManager).lastAbandonedAudioFocusRequest)
    }

    @Test
    fun `plays even if the audio focus is refused`() {
        shadowOf(audioManager).setNextFocusRequestResponse(AudioManager.AUDIOFOCUS_REQUEST_FAILED)
        startWithSound(athan)
        assertTrue(players.single().isReallyPlaying)
    }

    @Test
    fun `a player that hangs ends after 5 minutes`() {
        ShadowMediaPlayer.addMediaInfo(DataSource.toDataSource(app, athanSound), MediaInfo(3_600_000, 0))
        startWithSound(athan)
        pass(300)
        assertTrue(service.isStoppedBySelf)
        assertEquals(ShadowMediaPlayer.State.END, players.single().state)
    }

    @Test
    fun `a reminder vibrates twice, stays for 15 seconds and leaves a quiet notification until the athan`() {
        now = at("15:09:01")
        start(reminder)
        assertArrayEquals(longArrayOf(0, 300, 200, 300, 1_000), vibrator.pattern)
        assertEquals("only the pause repeats", 4, vibrator.repeat)
        assertEquals("in 10 minutes", notification().text())
        pass(2)
        assertFalse(vibrator.isVibrating)
        pass(12)
        assertNotNull(AlertService.running.value)
        now = at("15:09:16")
        pass(1)
        assertTrue(service.isStoppedBySelf)

        val left = app.shownNotifications().getNotification(AlertNotifications.FINISHED_REMINDER_ID)
        assertEquals("Asr" to "Athan at 3:19 PM", left.title() to left.text())
        assertEquals(Duration.between(now, reminder.athanAt).toMillis(), left.timeoutAfter)
        assertNull(left.fullScreenIntent)
        assertEquals("no sound or pop-up", Notification.GROUP_ALERT_SUMMARY, left.groupAlertBehavior)
        val channel = channel(left)
        assertEquals("doesn't turn the display on", NotificationManager.IMPORTANCE_LOW, channel.importance)
        assertNull(channel.sound)
        assertFalse(channel.shouldVibrate())
    }

    @Test
    fun `a pause doesn't stop an alert that runs`() {
        start(athan)
        app.data.settings.update { it.copy(pause = pauseUntil(now.plusSeconds(3600))) }
        assertEquals(athan, AlertService.running.value?.alert)
        assertTrue(vibrator.isVibrating)
    }

    @Test
    fun `the reminder for Jumuah doesn't speak of an athan`() {
        start(Alert(AlertKind.REMINDER, PrayerId.JUMUAH, at("2027-01-01T13:30"), at("2027-01-01T13:20")))
        pass(16)
        val left = app.shownNotifications().getNotification(AlertNotifications.FINISHED_REMINDER_ID)
        assertEquals("Jumuah" to "Prayer at 1:30 PM", left.title() to left.text())
    }

    @Test
    fun `a reminder plays the watch's sound for at most 10 seconds`() {
        startWithSound(reminder)
        assertEquals(DataSource.toDataSource(app, Settings.System.DEFAULT_NOTIFICATION_URI), players.single().dataSource)
        pass(9)
        assertTrue(players.single().isReallyPlaying)
        pass(1)
        assertEquals(ShadowMediaPlayer.State.END, players.single().state)
        assertFalse(service.isStoppedBySelf)
        pass(5)
        assertTrue(service.isStoppedBySelf)
    }

    @Test
    fun `the screen of a reminder stays when its sound is short`() {
        ShadowMediaPlayer.addMediaInfo(
            DataSource.toDataSource(app, Settings.System.DEFAULT_NOTIFICATION_URI), MediaInfo(1_000, 0),
        )
        startWithSound(reminder)
        pass(14)
        assertNotNull(AlertService.running.value)
        pass(1)
        assertNull(AlertService.running.value)
    }

    @Test
    fun `a late reminder says how long it really is until the athan`() {
        now = at("15:12:30")
        start(reminder)
        assertEquals("in 7 minutes", notification().text())
        assertEquals(7, AlertService.running.value?.minutesLeft)
    }

    @Test
    fun `an alert that starts a little early has the usual texts`() {
        now = at("15:08:58")
        start(reminder)
        assertEquals("in 10 minutes", notification().text())
        AlertService.stop()
        now = at("15:18:58")
        start(athan)
        assertEquals("Asr, 3:19 PM" to "Time for athan", notification().title() to notification().text())
        assertTrue(vibrator.isVibrating)
    }

    @Test
    fun `vibrates if the alarm volume is 0`() {
        audioManager.setStreamVolume(AudioManager.STREAM_ALARM, 0, 0)
        startWithSound(athan)
        assertTrue(vibrator.isVibrating)
        assertTrue(players.isEmpty())
        assertEquals(AlertResult.VIBRATED, app.alerts.log.entries.value.first().result)
        pass(30)
        assertTrue(service.isStoppedBySelf)
    }

    @Test
    fun `vibrates if the sound can't be played`() {
        ShadowMediaPlayer.addException(DataSource.toDataSource(app, athanSound), IOException("broken"))
        startWithSound(athan)
        assertTrue(vibrator.isVibrating)
        pass(30)
        assertTrue(service.isStoppedBySelf)
    }

    @Test
    fun `vibrates if the sound breaks off`() {
        startWithSound(athan)
        pass(1)
        players.single().invokeErrorListener(1, 0)
        assertEquals(ShadowMediaPlayer.State.END, players.single().state)
        assertTrue(vibrator.isVibrating)
        pass(30)
        assertTrue(service.isStoppedBySelf)
    }

    @Test
    fun `a newer alert replaces the running one completely`() {
        startWithSound(reminder)
        val firstId = service.lastForegroundNotificationId
        pass(5)
        start(athan)
        assertEquals(ShadowMediaPlayer.State.END, players[0].state)
        assertTrue(players[1].isReallyPlaying)
        assertEquals(athan, AlertService.running.value?.alert)
        // Android alerts only for a new notification
        assertNotEquals(firstId, service.lastForegroundNotificationId)
        assertAlerts(notification())
        pass(20)
        assertEquals("the reminder's limits are gone", athan, AlertService.running.value?.alert)
        assertTrue(players[1].isReallyPlaying)
        assertNull(app.shownNotifications().getNotification(AlertNotifications.FINISHED_REMINDER_ID))

        app.data.settings.update { it.copy(alertType = AlertType.VIBRATE) }
        start(athan)
        assertEquals(ShadowMediaPlayer.State.END, players[1].state)
        assertTrue(vibrator.isVibrating)
    }

    private val jumuah = Alert(AlertKind.REMINDER, PrayerId.JUMUAH, at("15:49"), at("15:21"))

    @Test
    fun `a reminder doesn't interrupt an athan, but shows quietly`() {
        startWithSound(athan)
        val running = AlertService.running.value
        val id = service.lastForegroundNotificationId
        val shown = notification()
        pass(120)
        now = at("15:21:01")
        start(jumuah)

        assertTrue(players.single().isReallyPlaying)
        assertEquals("its screen and Stop stay", running, AlertService.running.value)
        assertNotSame("Android expects one after every start", shown, notification())
        assertEquals(shown.title() to shown.text(), notification().title() to notification().text())
        assertTrue(notification().flags and Notification.FLAG_ONLY_ALERT_ONCE != 0)
        assertEquals("the same one, so that the watch doesn't show it again", id, service.lastForegroundNotificationId)
        val left = app.shownNotifications().getNotification(AlertNotifications.FINISHED_REMINDER_ID)
        assertEquals("Jumuah" to "Prayer at 3:49 PM", left.title() to left.text())
        val logged = app.alerts.log.entries.value.first()
        assertEquals(jumuah to AlertResult.NOTIFICATION, logged.alert to logged.result)

        pass(20)
        assertFalse("the reminder's limits don't count", service.isStoppedBySelf)
        pass(40)
        assertNull(AlertService.running.value)
        assertEquals("the last start, or Android keeps the service", startId, service.stopSelfId)
    }

    @Test
    fun `an athan and a reminder that start together leave the athan`() {
        AlertService.start(app, athan)
        AlertService.start(app, jumuah)
        repeat(2) { controller.get().onStartCommand(shadowOf(app as Application).nextStartedService, 0, ++startId) }
        assertEquals(athan, AlertService.running.value?.alert)
        assertTrue(vibrator.isVibrating)
        AlertService.stop()
        assertNull(AlertService.running.value)
        assertTrue(service.isStoppedBySelf)
    }

    @Test
    fun `right after Stop a reminder comes as usual`() {
        start(athan)
        AlertService.stop()
        start(jumuah)
        assertEquals(jumuah, AlertService.running.value?.alert)
        assertTrue(vibrator.isVibrating)
        assertEquals(AlertResult.VIBRATED, app.alerts.log.entries.value.first().result)
    }

    @Test
    fun `Stop on the notification ends everything`() {
        for (alert in listOf(athan, reminder)) {
            start(alert)
            val stop = notification().actions.single()
            assertEquals(if (alert == athan) "Stop" else "OK", stop.title)
            assertEquals("swiping it away does the same", stop.actionIntent, notification().deleteIntent)
            app.deliver(shadowOf(stop.actionIntent).savedIntent)
            assertTrue(service.isStoppedBySelf)
            assertNull(AlertService.running.value)
            pass(3)
            assertFalse(vibrator.isVibrating)
            assertNull(app.shownNotifications().getNotification(AlertNotifications.FINISHED_REMINDER_ID))
        }
    }

    @Test
    fun `the notification has a full-screen intent and a vibration that nobody feels`() {
        start(athan)
        assertEquals("Asr, 3:19 PM" to "Time for athan", notification().title() to notification().text())
        assertEquals(Notification.CATEGORY_ALARM, notification().category)
        assertEquals(Notification.VISIBILITY_PUBLIC, notification().visibility)
        val screen: PendingIntent = notification().fullScreenIntent
        assertEquals(AlertActivity::class.java.name, shadowOf(screen).savedIntent.component?.className)

        assertAlerts(notification())
        val channel = channel(notification())
        assertNull(channel.sound)
        assertArrayEquals(longArrayOf(0, 1), channel.vibrationPattern)
        assertEquals(ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED, controller.get().foregroundServiceType)
    }

    @Test
    fun `replaces the channel of older versions, which had no vibration`() {
        manager.createNotificationChannel(NotificationChannel("alerts", "Old", NotificationManager.IMPORTANCE_HIGH))
        start(athan)
        assertNull(manager.getNotificationChannel("alerts"))
        assertNotEquals("alerts", notification().channelId)
    }

    @Test
    fun `the notification is in the language of the settings`() {
        app.data.settings.update { it.copy(language = Language.ARABIC) }
        start(athan)
        assertEquals("العصر، 3:19 م" to "حان وقت الأذان", notification().title() to notification().text())
        assertEquals("إيقاف", notification().actions.single().title)
        AlertService.stop()
        now = at("15:09")
        start(reminder)
        assertEquals("بعد 10 دقائق", notification().text())
    }

    @Test
    fun `keeps the watch awake while the alert runs`() {
        ShadowPowerManager.clearWakeLocks()
        AlertService.start(app, athan)
        assertTrue("until the service has started", ShadowPowerManager.getLatestWakeLock().isHeld)
        controller.get().onStartCommand(shadowOf(app as Application).nextStartedService, 0, ++startId)
        val lock: PowerManager.WakeLock = ShadowPowerManager.getLatestWakeLock()
        pass(29)
        assertTrue(lock.isHeld)
        controller.get().onDestroy()
        assertFalse(lock.isHeld)
    }

    /** The one that turns the display on, if it was used. */
    private fun displayLock() = ShadowPowerManager.getLatestWakeLock()
        ?.takeIf { shadowOf(it).tag.endsWith(":alert-display") && it.isHeld }

    @Test
    fun `turns the display on for a moment if it is still off after 2 seconds`() {
        shadowOf(power).turnScreenOn(false)
        for (alert in listOf(reminder, athan)) {
            start(alert)
            pass(1)
            assertNull("a full-screen intent comes first", displayLock())
            pass(1)
            assertNotNull(displayLock())
            pass(11)
            assertNull(displayLock())
            assertNotNull(AlertService.running.value)
        }
    }

    @Test
    fun `leaves a display alone that is on`() {
        shadowOf(power).turnScreenOn(false)
        start(athan)
        pass(1)
        shadowOf(power).turnScreenOn(true)
        pass(5)
        assertNull(displayLock())
    }

    @Test
    fun `turns the display on neither after Stop nor twice for a replaced alert`() {
        shadowOf(power).turnScreenOn(false)
        start(athan)
        pass(1)
        AlertService.stop()
        pass(5)
        assertNull(displayLock())

        start(reminder)
        pass(1)
        start(athan)
        pass(1)
        assertNull("the reminder's wake-up is gone", displayLock())
        pass(1)
        val lock = displayLock()
        assertNotNull(lock)
        AlertService.stop()
        assertFalse(lock!!.isHeld)
    }

    @Test
    fun `releases the display when a newer alert starts or the service ends`() {
        shadowOf(power).turnScreenOn(false)
        start(reminder)
        pass(2)
        val first = displayLock()!!
        start(athan)
        assertFalse(first.isHeld)
        pass(2)
        val second = displayLock()!!
        controller.get().onDestroy()
        assertFalse(second.isHeld)
    }

    @Test
    fun `turns the display on even if the sound breaks off`() {
        shadowOf(power).turnScreenOn(false)
        startWithSound(athan)
        pass(1)
        players.single().invokeErrorListener(1, 0)
        pass(1)
        assertNotNull(displayLock())
    }

    @Test
    fun `opens the alert screen itself only with the permission`() {
        ShadowSettings.setCanDrawOverlays(false)
        start(athan)
        assertNull(shadowOf(app as Application).nextStartedActivity)

        ShadowSettings.setCanDrawOverlays(true)
        start(athan)
        val opened = shadowOf(app as Application).nextStartedActivity
        assertEquals(AlertActivity::class.java.name, opened.component?.className)
        assertNotEquals(0, opened.flags and Intent.FLAG_ACTIVITY_NEW_TASK)
        assertNull(shadowOf(app as Application).nextStartedActivity)
        // So the full-screen intent and a newer alert use the screen that is open
        val screen = app.packageManager.getActivityInfo(opened.component!!, 0)
        assertEquals(ActivityInfo.LAUNCH_SINGLE_INSTANCE, screen.launchMode)
    }

    private fun id() = service.lastForegroundNotificationId
    private fun openScreen() = Robolectric.buildActivity(AlertActivity::class.java).setup()

    @Test
    fun `the notification is quiet while the alert screen shows, also for the next alert`() {
        ShadowSettings.setCanDrawOverlays(true)
        start(reminder)
        assertQuiet(notification())
        val id = id()
        val screen = openScreen()
        pass(5)
        assertEquals("not posted again", id, id())

        ShadowSettings.setCanDrawOverlays(false)
        start(athan)
        assertQuiet(notification())
        assertNotEquals(id, id())
        assertEquals("Time for athan", notification().text())
        pass(5)
        assertQuiet(notification())
        screen.pause().stop().destroy()
    }

    @Test
    fun `the notification alerts after all if the alert screen doesn't open`() {
        ShadowSettings.setCanDrawOverlays(true)
        start(athan)
        val id = id()
        pass(2)
        assertQuiet(notification())
        pass(1)
        assertAlerts(notification())
        assertNotEquals("Android alerts only for a new notification", id, id())
        assertTrue(vibrator.isVibrating)
        AlertService.stop()
    }

    @Test
    fun `the check also comes if the sound breaks off, but not after Stop`() {
        ShadowSettings.setCanDrawOverlays(true)
        startWithSound(athan)
        pass(1)
        players.single().invokeErrorListener(1, 0)
        pass(2)
        assertAlerts(notification())

        start(athan)
        val id = id()
        AlertService.stop()
        pass(5)
        assertEquals(id, id())
    }

    @Test
    fun `a notification that already shows goes away when the screen opens`() {
        start(athan)
        assertAlerts(notification())
        val id = id()
        val screen = openScreen()
        assertQuiet(notification())
        assertNotEquals("a new one, so that Android removes the old one", id, id())
        screen.pause().stop().destroy()
    }

    @Test
    fun `an open screen doesn't count while the display is off or once it closes`() {
        val screen = Robolectric.buildActivity(MainActivity::class.java).setup()
        shadowOf(power).turnScreenOn(false)
        start(athan)
        assertAlerts(notification())
        shadowOf(power).turnScreenOn(true)
        pass(3)
        assertQuiet(notification())

        AlertService.stop()
        screen.pause()
        start(athan)
        assertAlerts(notification())
        screen.stop().destroy()
    }

    @Test
    fun `without the permission the notification alerts at once and stays`() {
        start(athan)
        assertAlerts(notification())
        val id = id()
        pass(5)
        assertEquals(id, id())
    }

    @Test
    fun `asks the watch for no notifications over Stop`() {
        val alertScreen = app.packageManager.getActivityInfo(ComponentName(app, AlertActivity::class.java), 0)
        assertNotEquals(0, alertScreen.flags and ActivityInfo.FLAG_IMMERSIVE)
    }

    @Test
    fun `alerts even if the alert screen can't open`() {
        ShadowSettings.setCanDrawOverlays(true)
        shadowOf(power).turnScreenOn(false)
        // No such activity makes startActivity throw
        shadowOf(app.packageManager).removeActivity(ComponentName(app, AlertActivity::class.java))
        shadowOf(app as Application).checkActivities(true)
        start(athan)
        assertTrue(vibrator.isVibrating)
        assertEquals(AlertResult.VIBRATED, app.alerts.log.entries.value.first().result)
        pass(2)
        assertNotNull(displayLock())
    }

    @Test
    fun `alerts even if Android refuses the foreground service`() {
        service.setThrowInStartForeground(IllegalStateException("refused"))
        start(athan)
        assertTrue(vibrator.isVibrating)
        assertNotNull(app.shownNotifications().getNotification(AlertNotifications.REFUSED_ID))
    }

    @Test
    fun `logs when the vibration started`() {
        start(athan)
        assertEquals(LoggedAlert(athan, AlertResult.VIBRATED, now), app.alerts.log.entries.value.first())
        assertEquals(Duration.ofSeconds(2), app.alerts.log.entries.value.first().delay)
    }

    @Test
    fun `a stop without an alert does nothing`() {
        StopReceiver().onReceive(app, Intent())
        assertFalse(service.isStoppedBySelf)
    }
}

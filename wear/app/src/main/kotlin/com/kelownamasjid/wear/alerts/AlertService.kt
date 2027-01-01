package com.kelownamasjid.wear.alerts

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import androidx.core.app.ServiceCompat
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.AlertNotifications.Companion.FIRST_RUNNING_ID
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.appData
import java.time.Duration
import java.time.Instant
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONObject

/** [minutesLeft] until the athan, for a reminder. Not always the minutes of the settings, because it may be late. */
data class RunningAlert(val alert: Alert, val minutesLeft: Int)

/** Vibrates or plays the sound of one alert. A newer alert replaces it, but a reminder never replaces an athan. */
class AlertService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val notifications by lazy { AlertNotifications(this) }
    private val vibration by lazy { AlertVibration(this) }
    private val sound by lazy { AlertSound(this) }
    private val display by lazy { AlertDisplay(this) }
    private val wakeLock by lazy { newWakeLock(this, "alert") }
    private val app get() = applicationContext as PrayerTimesApp
    private var lastStartId = 0
    private var notificationId = 0
    private var isPostedQuietly = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStartId = startId
        val alert = intent?.getStringExtra(EXTRA_ALERT)?.let { Alert.fromJson(JSONObject(it)) }
        val running = runningAlert.value
        when {
            alert == null -> stopSelf(startId)
            alert.kind == AlertKind.REMINDER && running?.alert?.kind == AlertKind.ATHAN -> {
                // Android expects this after every start. The same notification again changes nothing on the watch.
                startInForeground(running, isPostedQuietly, isRepeated = true)
                showQuietly(this, alert)
            }
            else -> begin(alert)
        }
        return START_NOT_STICKY
    }

    private fun begin(alert: Alert) {
        silence()
        wakeLock.acquire((MAX_SOUND + Duration.ofSeconds(30)).toMillis())
        val new = RunningAlert(alert, minutesLeft(alert, appData.now()))
        post(new, isQuiet = display.canOpenAlertScreen || isOnScreen())
        service = this
        runningAlert.value = new

        val playsSound = appData.settings.current.alertType == AlertType.SOUND &&
            sound.start(alert.kind, onEnd = { onSoundEnd(alert) }, onError = { vibrate(alert) })
        if (!playsSound) {
            vibrate(alert)
        } else if (alert.kind == AlertKind.ATHAN) {
            endAfter(MAX_SOUND)
        } else {
            handler.postDelayed(sound::stop, REMINDER_SOUND.toMillis())
            endAfter(REMINDER)
        }
        // Last, so that it can't delay the vibration or the sound
        display.show(::checkScreen)
        alerts.log.add(alert, if (playsSound) AlertResult.PLAYED else AlertResult.VIBRATED, appData.now())
    }

    /** [isQuiet] while the alert is on the screen anyway, because the watch would show the notification over Stop. */
    private fun post(alert: RunningAlert, isQuiet: Boolean) {
        // A new number every time: Android alerts for a new notification, not for a changed one, and removes the old one
        notificationId = if (notificationId == FIRST_RUNNING_ID) FIRST_RUNNING_ID + 1 else FIRST_RUNNING_ID
        isPostedQuietly = isQuiet
        startInForeground(alert, isQuiet, isRepeated = false)
    }

    @SuppressLint("InlinedApi") // ServiceCompat leaves out the type before Android 14
    private fun startInForeground(alert: RunningAlert, isQuiet: Boolean, isRepeated: Boolean) {
        try {
            ServiceCompat.startForeground(
                this, notificationId, notifications.running(alert, isQuiet, isRepeated),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED,
            )
        } catch (e: IllegalStateException) {
            // Vibrates and plays anyway, as long as Android lets it
            Log.e(TAG, "Android refused the foreground service", e)
            if (!isQuiet) notifications.showRefused(alert)
        }
    }

    private fun isOnScreen() = display.isOn && app.screenInFront?.isFinishing == false

    /** Android can refuse to open the alert screen without an error. Then the notification must show. */
    private fun checkScreen() {
        val alert = runningAlert.value ?: return
        if (isPostedQuietly != isOnScreen()) post(alert, isQuiet = !isPostedQuietly)
    }

    /** Takes away the notification that may be showing over the screen. */
    private fun onScreenOpened() {
        val alert = runningAlert.value ?: return
        if (!isPostedQuietly) post(alert, isQuiet = true)
    }

    private fun vibrate(alert: Alert) {
        silence()
        vibration.start(alert.kind)
        endAfter(if (alert.kind == AlertKind.ATHAN) ATHAN_VIBRATION else REMINDER)
    }

    /** The screen of a reminder stays, even if its sound is short. */
    private fun onSoundEnd(alert: Alert) = if (alert.kind == AlertKind.ATHAN) end() else sound.stop()

    private fun endAfter(time: Duration) {
        handler.postDelayed(::endByItself, time.toMillis())
    }

    private fun endByItself() {
        runningAlert.value?.alert?.takeIf { it.kind == AlertKind.REMINDER }?.let(notifications::showFinishedReminder)
        end()
    }

    private fun end() {
        silence()
        display.hide()
        runningAlert.value = null
        // With the number the service stays if a newer alert is already on its way
        stopSelf(lastStartId)
    }

    private fun silence() {
        handler.removeCallbacksAndMessages(null)
        sound.stop()
        vibration.stop()
    }

    override fun onDestroy() {
        silence()
        display.hide()
        service = null
        runningAlert.value = null
        if (wakeLock.isHeld) wakeLock.release()
        super.onDestroy()
    }

    companion object {
        private const val TAG = "AlertService"
        private const val EXTRA_ALERT = "alert"

        private val ATHAN_VIBRATION = Duration.ofSeconds(30)
        private val REMINDER = Duration.ofSeconds(15)
        private val REMINDER_SOUND = Duration.ofSeconds(10)

        // The athan takes three minutes and ends by itself. This is for a player that hangs.
        private val MAX_SOUND = Duration.ofMinutes(5)

        // Main thread only
        private var service: AlertService? = null
        private val runningAlert = MutableStateFlow<RunningAlert?>(null)

        /** The alert that runs now, null if there is none. */
        val running: StateFlow<RunningAlert?> = runningAlert.asStateFlow()

        fun start(context: Context, alert: Alert) {
            // Not released but timed: the service may start only after the alarm's own wake lock has ended
            newWakeLock(context, "alert-start").acquire(Duration.ofSeconds(10).toMillis())
            val intent = Intent(context, AlertService::class.java).putExtra(EXTRA_ALERT, alert.toJson().toString())
            try {
                context.startForegroundService(intent)
            } catch (e: IllegalStateException) {
                Log.e(TAG, "Android refused to start the alert", e)
                val now = context.appData.now()
                AlertNotifications(context).showRefused(RunningAlert(alert, minutesLeft(alert, now)))
                context.alerts.log.add(alert, AlertResult.NOTIFICATION, now)
            }
        }

        /** For a reminder that comes during an athan. */
        fun showQuietly(context: Context, reminder: Alert) {
            AlertNotifications(context).showFinishedReminder(reminder)
            context.alerts.log.add(reminder, AlertResult.NOTIFICATION, context.appData.now())
        }

        /** Stops the running alert, if there is one. */
        fun stop() {
            service?.end()
        }

        /** Every screen of the app shows a running alert. They call this in onResume and [screenClosed] in onPause. */
        fun screenOpened(screen: Activity) {
            (screen.application as PrayerTimesApp).screenInFront = screen
            service?.onScreenOpened()
        }

        fun screenClosed(screen: Activity) {
            val app = screen.application as PrayerTimesApp
            if (app.screenInFront == screen) app.screenInFront = null
        }

        private fun minutesLeft(alert: Alert, now: Instant): Int {
            // Not 11 minutes if the alarm for 10 arrived a moment early
            val seconds = Duration.between(maxOf(now, alert.trigger), alert.athanAt).seconds
            return ((seconds + 59) / 60).coerceAtLeast(1).toInt()
        }

        private fun newWakeLock(context: Context, name: String): PowerManager.WakeLock =
            context.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "${context.packageName}:$name")
                .apply { setReferenceCounted(false) }
    }
}

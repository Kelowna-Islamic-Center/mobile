package com.kelownamasjid.wear.alerts

import android.content.Context
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.Timetable
import java.time.Duration
import java.time.Instant
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Decides which alert starts and which alarms are set. The alarms only wake the watch, what is due comes from
 * the saved plan. So an alarm that arrives while the plan changes can't start a wrong alert or the same one twice.
 */
class AlertScheduler(private val context: Context) {
    private val store = AlertPlanStore(context)
    private val alarms = Alarms(context)
    private val planned = MutableStateFlow(store.load().alerts)

    val log = AlertLog(context)

    /** The alerts to come, in order. */
    val plan: StateFlow<List<Alert>> = planned.asStateFlow()

    /** For the alarms only: starts what is due and plans what comes next. */
    @Synchronized
    fun onAlarm() {
        val now = context.appData.now()
        val saved = store.load()
        val due = saved.alerts.filter { it.trigger <= now + EARLY_ALARM }
        val useful = due.filter { it.isStillUseful(now) }.sortedBy { it.trigger }
        val reminder = useful.lastOrNull { it.kind == AlertKind.REMINDER }
        val next = useful.lastOrNull { it.kind == AlertKind.ATHAN } ?: reminder
        next?.let { AlertService.start(context, it) }
        // The service would do the same, but Android may refuse to start it
        reminder?.takeIf { it != next }?.let { AlertService.showQuietly(context, it) }
        (due - setOfNotNull(next, reminder)).forEach(log::addMissed)
        plan(
            now,
            SavedPlan(
                alerts = saved.alerts - due.toSet(),
                lastStarted = next?.takeUnless { it.isTest } ?: saved.lastStarted,
                doneUntil = due.maxOfOrNull { it.trigger } ?: saved.doneUntil,
            ),
        )
    }

    /**
     * Plans again after any change, also after a restart. Doesn't start an alert that is due, but sets its alarm again,
     * which then arrives within seconds. Android allows starting the alert from an alarm, but not always from here.
     */
    @Synchronized
    fun replan() {
        val now = context.appData.now()
        val saved = store.load()
        val missed = saved.alerts.filter { it.trigger <= now && !it.isStillUseful(now) }
        missed.forEach(log::addMissed)
        plan(now, saved.copy(alerts = saved.alerts - missed.toSet()))
    }

    /** A test that takes the same way as a real athan. */
    @Synchronized
    fun addTest(prayer: PrayerId, delay: Duration) {
        val now = context.appData.now()
        val saved = store.load()
        plan(now, saved.copy(alerts = saved.alerts + Alert(AlertKind.ATHAN, prayer, now + delay, isTest = true)))
    }

    /** Keeps the tests and what is still due from [saved], but only tests in a pause, and replaces everything else. */
    private fun plan(now: Instant, saved: SavedPlan) {
        val data = context.appData
        val settings = data.settings.current
        val new = AlertPlanner.plan(Timetable(data.prayerTimes.days.value), settings, now)
        val isPaused = settings.pauseEnd(now) != null
        // Forgotten if the clock was hours ahead and is right again, because then the athan is still to come
        val lastStarted = saved.lastStarted?.takeIf { it.trigger <= now + MAX_DELAY }
        val doneUntil = saved.doneUntil?.takeIf { it <= now + EARLY_ALARM }
        val kept = saved.alerts.filter {
            if (it.isTest) it.trigger <= now + AlertPlanner.RANGE else it.trigger <= now && !isPaused
        }
        val toCome = new.alerts.filterNot {
            (doneUntil != null && it.trigger <= doneUntil) || (lastStarted != null && it.repeats(lastStarted))
        }
        val alerts = (kept + toCome).sortedBy { it.trigger }
        store.save(SavedPlan(alerts, lastStarted, doneUntil))
        // After an early alarm its time is still one of the wake times, for the tile and the complications
        alarms.set(alertTimes = alerts.map { it.trigger }, wakeTimes = new.wakeTimes)
        planned.value = alerts
    }

    /** A reminder is useless once its athan has come. */
    private fun Alert.isStillUseful(now: Instant) =
        trigger > now - MAX_DELAY && (kind == AlertKind.ATHAN || athanAt > now)

    private companion object {
        val MAX_DELAY: Duration = Duration.ofMinutes(10)
    }
}

val Context.alerts: AlertScheduler get() = (applicationContext as PrayerTimesApp).alerts

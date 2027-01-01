package com.kelownamasjid.wear.alerts

import android.app.Application
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Intent
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.Pause
import com.kelownamasjid.wear.data.PrayerApi
import com.kelownamasjid.wear.data.PrayerTimesStore
import com.kelownamasjid.wear.data.SavedDay
import com.kelownamasjid.wear.time.DayTimes
import com.kelownamasjid.wear.time.PrayerId
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneOffset
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.robolectric.Shadows.shadowOf

/** A Wednesday. */
val DEC_30: LocalDate = LocalDate.of(2026, 12, 30)

val WINTER_TIMES = mapOf(
    PrayerId.FAJR to "06:57", PrayerId.SHUROOQ to "08:55", PrayerId.DUHR to "13:01", PrayerId.ASR to "15:19",
    PrayerId.MAGHRIB to "17:05", PrayerId.ISHA to "18:44", PrayerId.JUMUAH to "13:30",
)

fun day(date: LocalDate, times: Map<PrayerId, String> = WINTER_TIMES) =
    DayTimes(date, times.mapValues { LocalTime.parse(it.value) })

/** "15:19" on December 30, or with a date such as "2027-01-01T15:19". */
fun at(local: String): Instant =
    LocalDateTime.parse(if ("T" in local) local else "${DEC_30}T$local").toInstant(ZoneOffset.ofHours(-7))

/** A pause that began long enough ago. */
fun pauseUntil(end: Instant) = Pause(from = end - Duration.ofDays(7), until = end)

/** Saved times for December 30 and 31, and a server that can't be reached. */
fun PrayerTimesApp.useWinterTimes(now: () -> Instant) {
    saveTimes(WINTER_TIMES)
    useOffline(now)
}

/** The saved times, and a server that can't be reached. A download fails before it returns, so no test depends on its timing. */
fun PrayerTimesApp.useOffline(now: () -> Instant) =
    useData(AppData(this, PrayerApi("http://127.0.0.1:1"), Dispatchers.Unconfined, now))

fun Application.saveTimes(times: Map<PrayerId, String>) {
    fun saved(date: LocalDate) = SavedDay(day(date, times), CalculationMethod.HANAFI)
    PrayerTimesStore(this).save(saved(DEC_30), saved(DEC_30.plusDays(1)))
}

fun Application.shownNotifications() = shadowOf(getSystemService(NotificationManager::class.java))

/** Calls the receivers that the manifest lists for [intent]. Robolectric doesn't do it by itself in this project. */
fun Application.deliver(intent: Intent) {
    val receivers = packageManager.queryBroadcastReceivers(intent, 0).map { it.activityInfo }
        .filter { it.name.startsWith("com.kelownamasjid.") }
    assertEquals("receivers for $intent", 1, receivers.size)
    assertTrue("works before the watch is unlocked", receivers.single().directBootAware)
    (Class.forName(receivers.single().name).getDeclaredConstructor().newInstance() as BroadcastReceiver).onReceive(this, intent)
}

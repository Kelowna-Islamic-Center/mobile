package com.kelownamasjid.wear.data

import android.util.Log
import com.kelownamasjid.wear.time.DayTimes
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

private const val TAG = "PrayerTimes"

/** The saved prayer times, and the only place that downloads and saves them. */
class PrayerTimesRepository(
    private val api: PrayerApi,
    private val store: PrayerTimesStore,
    private val method: () -> CalculationMethod,
    private val now: () -> Instant,
    private val onChanged: () -> Unit,
    dispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    // Own scope: a caller that is cancelled must not stop a download that others wait for
    private val scope = CoroutineScope(SupervisorJob() + dispatcher)
    private var running: Deferred<Boolean>? = null

    @Volatile
    private var saved = store.load()
    private val savedDays = MutableStateFlow(saved.map { it.day })

    /** Sorted by date, up to a week back. They stay usable while an update fails. */
    val days: StateFlow<List<DayTimes>> = savedDays.asStateFlow()

    private val updating = MutableStateFlow(false)

    /** Whether a download is running, by whoever asked for it. */
    val isUpdating: StateFlow<Boolean> = updating.asStateFlow()

    /** The method that the saved times of [date] were calculated with. Another one than in the settings until an update. */
    fun methodOf(date: LocalDate): CalculationMethod? = saved.find { it.day.date == date }?.method

    /**
     * Whether the times of the server's today or tomorrow are missing or were calculated with another method.
     * With Kelowna's date it would ask in vain while the server is still on the day before, see [serverDate].
     */
    fun needsUpdate(now: Instant = this.now()): Boolean {
        val today = serverDate(now)
        val method = method()
        return listOf(today, today.plusDays(1)).any { date ->
            saved.none { it.day.date == date && it.method == method }
        }
    }

    /** Downloads only if necessary. Returns whether the times are up to date afterwards. */
    suspend fun updateIfNeeded(): Boolean = !needsUpdate() || (update() && !needsUpdate())

    /** Downloads and saves the times, or waits for a download that is already running. Returns whether it worked. */
    suspend fun update(): Boolean = synchronized(this) {
        running?.takeIf { it.isActive } ?: start().also { running = it }
    }.await()

    private fun start(): Deferred<Boolean> {
        updating.value = true
        return scope.async {
            try {
                download()
            } finally {
                updating.value = false
            }
        }
    }

    private fun download(): Boolean {
        // Once more if the day or the method changed meanwhile
        val isSaved = try {
            downloadOnce() || downloadOnce()
        } catch (e: Exception) {
            Log.w(TAG, "Updating the prayer times failed", e)
            false
        }
        if (isSaved) onChanged()
        return isSaved
    }

    /** Returns false without saving if the times are no longer for the server's current day and method. */
    private fun downloadOnce(): Boolean {
        val date = serverDate(now())
        val method = method()
        val today = SavedDay(DayTimes(date, api.today(method)), method)
        val tomorrow = SavedDay(DayTimes(date.plusDays(1), api.tomorrow(method)), method)
        if (serverDate(now()) != date || method() != method) return false

        if (!store.save(today, tomorrow)) throw IOException("Saving failed")
        saved = store.load()
        savedDays.value = saved.map { it.day }
        return true
    }
}

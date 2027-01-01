package com.kelownamasjid.wear.data

import android.content.Context
import com.kelownamasjid.wear.PrayerTimesApp
import java.time.Instant
import java.util.concurrent.CopyOnWriteArrayList
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers

/** The single instances of the settings and the prayer times. */
class AppData(
    context: Context,
    api: PrayerApi = PrayerApi(),
    downloadDispatcher: CoroutineDispatcher = Dispatchers.IO,
    val now: () -> Instant = Instant::now,
) {
    private val listeners = CopyOnWriteArrayList<() -> Unit>()

    val settings = SettingsStore(context, ::notifyListeners)
    val prayerTimes = PrayerTimesRepository(
        api = api,
        store = PrayerTimesStore(context),
        method = { settings.current.calculationMethod },
        now = now,
        onChanged = ::notifyListeners,
        dispatcher = downloadDispatcher,
    )

    /**
     * Calls [listener] after every change of the settings or the saved times, also without an open screen.
     * It runs on the thread that made the change and before a background update ends, so its work isn't cut off.
     */
    fun onDataChanged(listener: () -> Unit) {
        listeners += listener
    }

    private fun notifyListeners() = listeners.forEach { it() }
}

val Context.appData: AppData get() = (applicationContext as PrayerTimesApp).data

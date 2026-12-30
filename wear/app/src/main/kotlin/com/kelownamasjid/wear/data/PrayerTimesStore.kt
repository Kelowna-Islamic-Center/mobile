package com.kelownamasjid.wear.data

import android.annotation.SuppressLint
import android.content.Context
import com.kelownamasjid.wear.time.DayTimes
import com.kelownamasjid.wear.time.PrayerId
import java.time.DateTimeException
import java.time.LocalDate
import java.time.LocalTime
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

data class SavedDay(val day: DayTimes, val method: CalculationMethod)

private const val KEY = "days"
private const val DAYS_KEPT = 7L

/** The downloaded times, readable before the watch is unlocked after a restart. */
class PrayerTimesStore(context: Context) {
    private val preferences = context.deviceProtectedPreferences("prayer_times")

    /** Sorted by date. Anything unreadable is left out. */
    fun load(): List<SavedDay> {
        val days = try {
            JSONArray(preferences.all[KEY] as? String ?: return emptyList())
        } catch (_: JSONException) {
            return emptyList()
        }
        return (0 until days.length())
            .mapNotNull { days.optJSONObject(it)?.toSavedDay() }
            .distinctBy { it.day.date }
            .sortedBy { it.day.date }
    }

    /**
     * Saves both days in one step, together with those of the week before.
     * Later days can only come from a time when the watch's clock was wrong, so they are dropped.
     * Returns whether it worked.
     */
    @SuppressLint("ApplySharedPref") // The caller has to know, and a background task may end right after this
    fun save(today: SavedDay, tomorrow: SavedDay): Boolean {
        val oldest = today.day.date.minusDays(DAYS_KEPT)
        val earlier = load().filter { it.day.date >= oldest && it.day.date < today.day.date }
        val json = JSONArray((earlier + today + tomorrow).map { it.toJson() })
        return preferences.edit().putString(KEY, json.toString()).commit()
    }
}

private fun SavedDay.toJson() = JSONObject()
    .put("date", day.date.toString())
    .put("method", method.name)
    .put("times", JSONObject(day.times.entries.associate { (id, time) -> id.apiId to time.toString() }))

private fun JSONObject.toSavedDay(): SavedDay? = try {
    val saved = getJSONObject("times")
    val times = PrayerId.entries.filter { saved.has(it.apiId) }.associateWith { LocalTime.parse(saved.getString(it.apiId)) }
    val method = CalculationMethod.entries.find { it.name == getString("method") }
    if (method == null || times.isEmpty()) null else SavedDay(DayTimes(LocalDate.parse(getString("date")), times), method)
} catch (_: JSONException) {
    null
} catch (_: DateTimeException) {
    null
}

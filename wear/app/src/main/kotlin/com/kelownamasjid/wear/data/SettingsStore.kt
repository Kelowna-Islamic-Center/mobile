package com.kelownamasjid.wear.data

import android.content.Context
import android.content.SharedPreferences
import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.REMINDER_PRAYERS
import java.time.Instant
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** The settings, readable before the watch is unlocked after a restart. */
class SettingsStore(context: Context, private val onChanged: () -> Unit) {
    private val preferences = context.deviceProtectedPreferences("settings")
    private val settings = MutableStateFlow(preferences.readSettings())

    val flow: StateFlow<Settings> = settings.asStateFlow()
    val current: Settings get() = settings.value

    fun update(change: (Settings) -> Settings) {
        synchronized(this) {
            val new = change(current)
            if (new == current) return
            preferences.write(new)
            settings.value = new
        }
        onChanged()
    }
}

private fun SharedPreferences.write(settings: Settings) = edit()
    .putStringSet("athans", settings.athans.mapTo(mutableSetOf()) { it.name })
    .putStringSet("reminders", settings.reminders.mapTo(mutableSetOf()) { it.name })
    .apply { settings.reminderMinutes.forEach { (prayer, minutes) -> putInt(minutesKey(prayer), minutes) } }
    .apply {
        settings.pause?.let { putLong("pausedFrom", it.from.toEpochMilli()).putLong("pausedUntil", it.until.toEpochMilli()) }
            ?: remove("pausedFrom").remove("pausedUntil")
    }
    .putString("alertType", settings.alertType.name)
    .putString("calculationMethod", settings.calculationMethod.name)
    .putString("iftarCountdown", settings.iftarCountdown.name)
    .putInt("hijriCorrection", settings.hijriCorrection)
    .putString("language", settings.language.name)
    .apply()

private fun minutesKey(prayer: PrayerId) = "minutesBefore.${prayer.name}"

private fun SharedPreferences.readSettings(): Settings {
    // Not the getters, they throw if a value has another type
    val saved = all
    val default = Settings()

    fun prayers(key: String, all: List<PrayerId>) =
        (saved[key] as? Set<*>)?.let { names -> all.filterTo(mutableSetOf()) { it.name in names } }

    fun instant(key: String) = (saved[key] as? Long)?.let(Instant::ofEpochMilli)

    fun minutes(key: String) = (saved[key] as? Int)?.takeIf { it in MINUTES_BEFORE_CHOICES }

    // Until version 1.0 there was one time for all prayers, and Jumuah had no reminder of its own
    val sharedMinutes = minutes("minutesBefore") ?: DEFAULT_MINUTES_BEFORE
    var reminders = prayers("reminders", REMINDER_PRAYERS) ?: default.reminders
    if (minutesKey(PrayerId.JUMUAH) !in saved && PrayerId.DUHR in reminders) reminders = reminders + PrayerId.JUMUAH

    return Settings(
        athans = prayers("athans", ATHAN_PRAYERS) ?: default.athans,
        reminders = reminders,
        reminderMinutes = REMINDER_PRAYERS.associateWith { minutes(minutesKey(it)) ?: sharedMinutes },
        pause = instant("pausedFrom")?.let { from -> instant("pausedUntil")?.let { until -> Pause(from, until) } },
        alertType = AlertType.entries.find { it.name == saved["alertType"] } ?: default.alertType,
        calculationMethod = CalculationMethod.entries.find { it.name == saved["calculationMethod"] } ?: default.calculationMethod,
        iftarCountdown = IftarCountdown.entries.find { it.name == saved["iftarCountdown"] } ?: default.iftarCountdown,
        hijriCorrection = (saved["hijriCorrection"] as? Int)?.takeIf { it in HIJRI_CORRECTIONS } ?: default.hijriCorrection,
        language = Language.entries.find { it.name == saved["language"] } ?: default.language,
    )
}

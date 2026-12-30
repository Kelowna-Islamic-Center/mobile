package com.kelownamasjid.wear.data

import android.content.Context
import android.content.SharedPreferences
import com.kelownamasjid.wear.time.ATHAN_PRAYERS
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
    .putInt("minutesBefore", settings.minutesBefore)
    .putString("alertType", settings.alertType.name)
    .putString("calculationMethod", settings.calculationMethod.name)
    .putString("language", settings.language.name)
    .apply()

private fun SharedPreferences.readSettings(): Settings {
    // Not the getters, they throw if a value has another type
    val saved = all
    val default = Settings()

    fun prayers(key: String) = (saved[key] as? Set<*>)?.let { names -> ATHAN_PRAYERS.filterTo(mutableSetOf()) { it.name in names } }
    return Settings(
        athans = prayers("athans") ?: default.athans,
        reminders = prayers("reminders") ?: default.reminders,
        minutesBefore = (saved["minutesBefore"] as? Int)?.takeIf { it in MINUTES_BEFORE_CHOICES } ?: default.minutesBefore,
        alertType = AlertType.entries.find { it.name == saved["alertType"] } ?: default.alertType,
        calculationMethod = CalculationMethod.entries.find { it.name == saved["calculationMethod"] } ?: default.calculationMethod,
        language = Language.entries.find { it.name == saved["language"] } ?: default.language,
    )
}

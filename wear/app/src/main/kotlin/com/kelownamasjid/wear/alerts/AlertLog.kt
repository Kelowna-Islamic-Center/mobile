package com.kelownamasjid.wear.alerts

import android.content.Context
import androidx.core.content.edit
import com.kelownamasjid.wear.data.deviceProtectedPreferences
import java.time.Duration
import java.time.Instant
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * What an alert did. [NOTIFICATION]: there was only a notification, because Android refused to start it, or because a
 * reminder doesn't interrupt an athan.
 */
enum class AlertResult { VIBRATED, PLAYED, NOTIFICATION, MISSED }

/** [startedAt] is when the vibration or sound really started, null if the alert was missed. */
data class LoggedAlert(val alert: Alert, val result: AlertResult, val startedAt: Instant?) {
    /** An alarm that arrived a moment early counts as on time. A longer time before it means that the clock was set back. */
    val delay: Duration? get() = startedAt?.let {
        Duration.between(alert.trigger, it).takeUnless { delay -> delay.isNegative && delay >= EARLY_ALARM.negated() } ?: Duration.ZERO
    }
}

/** The last alerts, to check on a real watch whether they come on time. */
class AlertLog(context: Context) {
    private val preferences = context.deviceProtectedPreferences("alert_log")
    private val logged = MutableStateFlow(load())

    /** The newest first. */
    val entries: StateFlow<List<LoggedAlert>> = logged.asStateFlow()

    fun add(alert: Alert, result: AlertResult, startedAt: Instant) = add(LoggedAlert(alert, result, startedAt))

    fun addMissed(alert: Alert) = add(LoggedAlert(alert, AlertResult.MISSED, startedAt = null))

    @Synchronized
    private fun add(entry: LoggedAlert) {
        logged.value = (listOf(entry) + logged.value).take(SIZE)
        preferences.edit { putString(KEY, JSONArray(logged.value.map { it.toJson() }).toString()) }
    }

    private fun load(): List<LoggedAlert> = try {
        val json = JSONArray(preferences.getString(KEY, null) ?: "[]")
        (0 until json.length()).mapNotNull { json.optJSONObject(it)?.toLoggedAlert() }
    } catch (_: JSONException) {
        emptyList()
    }

    private fun LoggedAlert.toJson() = JSONObject()
        .put("alert", alert.toJson())
        .put("result", result.name)
        .put("startedAt", startedAt?.toEpochMilli())

    private fun JSONObject.toLoggedAlert(): LoggedAlert? {
        val alert = optJSONObject("alert")?.let(Alert::fromJson) ?: return null
        val result = AlertResult.entries.find { it.name == optString("result") } ?: return null
        return LoggedAlert(alert, result, if (has("startedAt")) Instant.ofEpochMilli(optLong("startedAt")) else null)
    }

    private companion object {
        const val KEY = "entries"
        const val SIZE = 20
    }
}

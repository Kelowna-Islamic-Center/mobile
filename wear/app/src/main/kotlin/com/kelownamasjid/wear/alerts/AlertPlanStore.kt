package com.kelownamasjid.wear.alerts

import android.annotation.SuppressLint
import android.content.Context
import android.util.Log
import com.kelownamasjid.wear.data.deviceProtectedPreferences
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** The [alerts] that are set as alarms, in order, and the last one that was started, except tests. */
data class SavedPlan(val alerts: List<Alert> = emptyList(), val lastStarted: Alert? = null)

/** Keeps the plan, so that an alert that was due during a restart isn't lost. */
class AlertPlanStore(context: Context) {
    private val preferences = context.deviceProtectedPreferences("alert_plan")

    fun load(): SavedPlan = try {
        val json = JSONObject(preferences.getString(KEY, null) ?: "{}")
        val alerts = json.optJSONArray("alerts") ?: JSONArray()
        SavedPlan(
            alerts = (0 until alerts.length()).mapNotNull { alerts.optJSONObject(it)?.let(Alert::fromJson) },
            lastStarted = json.optJSONObject("lastStarted")?.let(Alert::fromJson),
        )
    } catch (_: JSONException) {
        SavedPlan()
    }

    @SuppressLint("ApplySharedPref") // The watch can restart at any time, and this must not start an alert again
    fun save(plan: SavedPlan) {
        val json = JSONObject()
            .put("alerts", JSONArray(plan.alerts.map { it.toJson() }))
            .put("lastStarted", plan.lastStarted?.toJson())
        if (!preferences.edit().putString(KEY, json.toString()).commit()) Log.e(TAG, "Saving the plan failed")
    }

    private companion object {
        const val KEY = "plan"
        const val TAG = "AlertPlanStore"
    }
}

package com.kelownamasjid.wear.alerts

import com.kelownamasjid.wear.time.PrayerId
import java.time.Duration
import java.time.Instant
import org.json.JSONException
import org.json.JSONObject

/**
 * How much too early an alarm may arrive. Android counts the time to it when it is set, and doesn't notice if the watch
 * then corrects its clock by less than a second. Its alert starts at once, because an alarm that is set again comes
 * after 5 seconds or more.
 */
val EARLY_ALARM: Duration = Duration.ofSeconds(2)

enum class AlertKind { ATHAN, REMINDER }

/** [athanAt] is the time of the athan or of Jumuah, [trigger] the time to alert. They differ for a reminder. */
data class Alert(
    val kind: AlertKind,
    val prayer: PrayerId,
    val athanAt: Instant,
    val trigger: Instant = athanAt,
    val isTest: Boolean = false,
) {
    /**
     * Whether this is the same alert as [other], although its time may have moved a little:
     * by an update of the prayer times, or because the watch corrected its clock.
     */
    fun repeats(other: Alert): Boolean =
        kind == other.kind && prayer == other.prayer &&
            Duration.between(trigger, athanAt) == Duration.between(other.trigger, other.athanAt) &&
            Duration.between(athanAt, other.athanAt).abs() < SAME_ATHAN

    fun toJson(): JSONObject = JSONObject()
        .put("kind", kind.name)
        .put("prayer", prayer.name)
        .put("athanAt", athanAt.toEpochMilli())
        .put("trigger", trigger.toEpochMilli())
        .put("isTest", isTest)

    companion object {
        private val SAME_ATHAN: Duration = Duration.ofMinutes(30)

        /** Null if it is unreadable. */
        fun fromJson(json: JSONObject): Alert? = try {
            Alert(
                kind = AlertKind.valueOf(json.getString("kind")),
                prayer = PrayerId.valueOf(json.getString("prayer")),
                athanAt = Instant.ofEpochMilli(json.getLong("athanAt")),
                trigger = Instant.ofEpochMilli(json.getLong("trigger")),
                isTest = json.getBoolean("isTest"),
            )
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
    }
}

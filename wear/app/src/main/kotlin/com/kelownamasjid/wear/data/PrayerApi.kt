package com.kelownamasjid.wear.data

import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.parsePrayerTime
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalTime
import org.json.JSONArray
import org.json.JSONException

class PrayerApi(
    private val baseUrl: String = "https://prayertimesfetch-ilgk6gl75q-uc.a.run.app",
    private val timeoutMillis: Int = 20_000,
) {
    /**
     * Blocks. Throws an [IOException] if there is no usable answer, also if the time of an athan is missing:
     * saved over a complete day, that athan would be silent. Shurooq and Jumuah can be missing.
     */
    fun today(method: CalculationMethod): Map<PrayerId, LocalTime> = request(method, day = null)

    /** Like [today], for the day after. */
    fun tomorrow(method: CalculationMethod): Map<PrayerId, LocalTime> = request(method, day = "tomorrow")

    private fun request(method: CalculationMethod, day: String?): Map<PrayerId, LocalTime> {
        val query = listOfNotNull(
            day?.let { "day=$it" },
            "method=hanbali".takeIf { method == CalculationMethod.HANBALI },
        ).joinToString("&")
        val connection = URL(if (query.isEmpty()) baseUrl else "$baseUrl?$query").openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = timeoutMillis
            connection.readTimeout = timeoutMillis
            if (connection.responseCode != HttpURLConnection.HTTP_OK) {
                throw IOException("Status code ${connection.responseCode}")
            }
            return parse(connection.inputStream.use { it.readBytes().decodeToString() })
        } finally {
            connection.disconnect()
        }
    }

    private fun parse(answer: String): Map<PrayerId, LocalTime> {
        val items = try {
            JSONArray(answer)
        } catch (e: JSONException) {
            throw IOException("The answer is not a JSON list", e)
        }
        val times = mutableMapOf<PrayerId, LocalTime>()
        for (i in 0 until items.length()) {
            val item = items.optJSONObject(i) ?: continue
            val id = PrayerId.fromApiId(item.optString("id")) ?: continue
            val start = parsePrayerTime(item.optString("start")) ?: continue
            times.putIfAbsent(id, start)
        }
        val missing = ATHAN_PRAYERS - times.keys
        if (missing.isNotEmpty()) throw IOException("The answer has no usable time for $missing")
        return times
    }
}

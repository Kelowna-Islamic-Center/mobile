package com.kelownamasjid.wear.data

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
    /** Blocks. Throws an [IOException] if there is no usable answer. */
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
        if (times.isEmpty()) throw IOException("No prayer times in the answer")
        return times
    }
}

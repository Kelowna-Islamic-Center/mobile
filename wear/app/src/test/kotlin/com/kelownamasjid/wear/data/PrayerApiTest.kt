package com.kelownamasjid.wear.data

import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId
import java.io.IOException
import java.time.LocalTime
import java.util.concurrent.CountDownLatch
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

private const val REAL_ANSWER =
    """[{"id":"fajr","start":"06:57 AM","iqamah":"06:57 AM","name":"Fajr - الفجر"},{"id":"shurooq","start":"08:55 AM","iqamah":"08:55 AM","name":"Shurooq - الشروق"},{"id":"duhr","start":"01:01 PM","iqamah":"01:30 PM","name":"Duhr - الظهر"},{"id":"asr","start":"03:19 PM","iqamah":"03:30 PM","name":"Asr - العصر"},{"id":"maghrib","start":"05:05 PM","iqamah":"05:05 PM","name":"Maghrib - المغرب"},{"id":"isha","start":"06:44 PM","iqamah":"07:30 PM","name":"Isha - العشاء"},{"id":"jumuah","start":"01:30 PM","iqamah":"01:30 PM","name":"Jumuah - الجمعة"}]"""

@RunWith(RobolectricTestRunner::class)
class PrayerApiTest {
    @get:Rule
    val server = FakeServer()

    private fun today() = server.api().today(CalculationMethod.HANAFI)

    @Test
    fun `asks for the day and the method`() {
        val api = server.api()
        for (method in CalculationMethod.entries) {
            api.today(method)
            api.tomorrow(method)
        }
        assertEquals(listOf("", "day=tomorrow", "method=hanbali", "day=tomorrow&method=hanbali"), server.requests)
    }

    @Test
    fun `reads the start times of a real answer`() {
        server.answer = { 200 to REAL_ANSWER }
        assertEquals(
            mapOf(
                PrayerId.FAJR to LocalTime.of(6, 57),
                PrayerId.SHUROOQ to LocalTime.of(8, 55),
                PrayerId.DUHR to LocalTime.of(13, 1),
                PrayerId.ASR to LocalTime.of(15, 19),
                PrayerId.MAGHRIB to LocalTime.of(17, 5),
                PrayerId.ISHA to LocalTime.of(18, 44),
                PrayerId.JUMUAH to LocalTime.of(13, 30),
            ),
            today(),
        )
    }

    @Test
    fun `leaves out entries that can't be used`() {
        server.answer = {
            200 to """[null, 5, {}, {"id":"witr","start":"09:00 PM"}, {"id":"shurooq"}, {"id":"jumuah","start":null},
                {"id":"fajr","start":"No Internet"}, {"id":"Fajr","start":"04:00 AM"}, {"id":"fajr","start":"05:00 AM"},
                {"id":"duhr","start":"01:00 PM"}, {"id":"asr","start":"05:00 PM"}, {"id":"maghrib","start":"09:00 PM"},
                {"id":"isha","start":"11:00 PM"}]"""
        }
        assertEquals(
            mapOf(
                PrayerId.FAJR to LocalTime.of(4, 0),
                PrayerId.DUHR to LocalTime.of(13, 0),
                PrayerId.ASR to LocalTime.of(17, 0),
                PrayerId.MAGHRIB to LocalTime.of(21, 0),
                PrayerId.ISHA to LocalTime.of(23, 0),
            ),
            today(),
        )
    }

    @Test
    fun `refuses answers without a usable time for every athan`() {
        for (prayer in ATHAN_PRAYERS) {
            val entry = "\"id\":\"${prayer.apiId}\",\"start\":\""
            for (broken in listOf(REAL_ANSWER.replace(entry, "\"id\":\"other\",\"start\":\""), REAL_ANSWER.replace(entry, entry + "No "))) {
                server.answer = { 200 to broken }
                assertThrows(broken, IOException::class.java) { today() }
            }
        }
    }

    @Test
    fun `refuses answers without prayer times`() {
        val answers = listOf(
            500 to REAL_ANSWER,
            404 to "",
            204 to "",
            200 to "",
            200 to "[]",
            200 to """[{"id":"fajr","start":"No Internet"}]""",
            200 to """{"error":"unavailable"}""",
            200 to "<html>Sign in to this Wi-Fi</html>",
            200 to REAL_ANSWER.dropLast(20),
        )
        for (answer in answers) {
            server.answer = { answer }
            assertThrows(answer.toString(), IOException::class.java) { today() }
        }
    }

    @Test
    fun `gives up when the server doesn't answer`() {
        val release = CountDownLatch(1)
        server.answer = { query -> release.await(); server.usualAnswer(query) }
        try {
            assertThrows(IOException::class.java) { server.api(timeoutMillis = 200).today(CalculationMethod.HANAFI) }
        } finally {
            release.countDown()
        }
    }
}

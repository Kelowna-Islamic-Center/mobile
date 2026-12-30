package com.kelownamasjid.wear.complication

import android.app.Application
import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.UserManager
import android.provider.Settings
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationText
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceService.ComplicationRequestListener
import androidx.wear.watchface.complications.datasource.ComplicationDataTimeline
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.PrayerApi
import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.inLanguage
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class AthanComplicationServiceTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private var now = at("13:55")
    private val services = listOf(PastAthanService::class.java, NextAthanService::class.java)

    private fun request(service: Class<out AthanComplicationService>, type: ComplicationType): ComplicationDataTimeline {
        var answer: ComplicationDataTimeline? = null
        val listener = object : ComplicationRequestListener {
            override fun onComplicationData(complicationData: ComplicationData?) = error("not a timeline")
            override fun onComplicationDataTimeline(complicationDataTimeline: ComplicationDataTimeline?) {
                answer = complicationDataTimeline
            }
        }
        Robolectric.buildService(service).create().get().onComplicationRequest(ComplicationRequest(1, type, false), listener)
        return checkNotNull(answer)
    }

    /** Like a watch face that knows timelines. */
    private fun ComplicationDataTimeline.shownAt(time: Instant) =
        timelineEntries.filter { it.validity.start <= time && time < it.validity.end }
            .minByOrNull { it.validity.end.epochSecond - it.validity.start.epochSecond }?.complicationData ?: defaultComplicationData

    private fun ComplicationText?.string() = this!!.getTextAt(app.resources, Instant.EPOCH).toString()

    /** Title, text, and what a screen reader says. */
    private fun ComplicationData.texts() = when (this) {
        is ShortTextComplicationData -> listOf(title, text, contentDescription)
        is LongTextComplicationData -> listOf(title, text, contentDescription)
        else -> error("$type")
    }.map { it.string() }

    private fun set(language: Language, is24Hours: Boolean) {
        app.data.settings.update { it.copy(language = language) }
        Settings.System.putString(app.contentResolver, Settings.System.TIME_12_24, if (is24Hours) "24" else "12")
    }

    @Test
    fun `every type in both languages, with 12 and 24 hours`() {
        app.useWinterTimes { now }
        val past = PastAthanService::class.java
        val next = NextAthanService::class.java
        val short = ComplicationType.SHORT_TEXT
        val long = ComplicationType.LONG_TEXT
        fun texts(service: Class<out AthanComplicationService>, type: ComplicationType) =
            request(service, type).also { assertEquals(it.defaultComplicationData, it.shownAt(now)) }.shownAt(now).texts()

        set(Language.ENGLISH, is24Hours = false)
        assertEquals(listOf("Duhr", "1:01", "Past athan: Duhr, 1:01 PM"), texts(past, short))
        assertEquals(listOf("Asr", "3:19", "Next athan: Asr, 3:19 PM"), texts(next, short))
        assertEquals(listOf("Past athan", "Duhr, 1:01 PM", "Past athan: Duhr, 1:01 PM"), texts(past, long))
        assertEquals(listOf("Next athan", "Asr, 3:19 PM", "Next athan: Asr, 3:19 PM"), texts(next, long))

        set(Language.ENGLISH, is24Hours = true)
        assertEquals(listOf("Asr", "15:19", "Next athan: Asr, 15:19"), texts(next, short))
        assertEquals(listOf("Next athan", "Asr, 15:19", "Next athan: Asr, 15:19"), texts(next, long))

        set(Language.ARABIC, is24Hours = false)
        assertEquals(listOf("الظهر", "1:01", "الأذان السابق: الظهر، 1:01 م"), texts(past, short))
        assertEquals(listOf("الأذان القادم", "العصر، 3:19 م", "الأذان القادم: العصر، 3:19 م"), texts(next, long))

        set(Language.ARABIC, is24Hours = true)
        assertEquals(listOf("العصر", "15:19", "الأذان القادم: العصر، 15:19"), texts(next, short))
    }

    @Test
    fun `changes at the athan by itself`() {
        app.useWinterTimes { now }
        val past = request(PastAthanService::class.java, ComplicationType.SHORT_TEXT)
        val next = request(NextAthanService::class.java, ComplicationType.SHORT_TEXT)
        fun shown(time: String) = listOf(past, next).map { it.shownAt(at(time)).texts()[0] }
        assertEquals(listOf("Duhr", "Asr"), shown("15:18:59"))
        assertEquals(listOf("Asr", "Maghrib"), shown("15:19"))
        assertEquals(listOf("Duhr", "Asr"), shown("2027-01-01T13:30"))
    }

    @Test
    fun `without times, and after the last ones, it says so`() {
        app.useData(AppData(app, PrayerApi("http://127.0.0.1:1")) { now })
        for (service in services) {
            assertEquals(listOf("Athan", "--:--"), request(service, ComplicationType.SHORT_TEXT).shownAt(now).texts().take(2))
        }
        app.useWinterTimes { now }
        for (service in services) {
            val later = at("2027-01-05T12:00")
            assertEquals("Athan", request(service, ComplicationType.SHORT_TEXT).shownAt(later).texts()[0])
            assertEquals("Open the app", request(service, ComplicationType.LONG_TEXT).shownAt(later).texts()[1])
        }
    }

    @Test
    fun `short texts have at most 7 characters`() {
        for (language in listOf(Language.ENGLISH, Language.ARABIC)) for (hours in listOf(false, true)) {
            set(language, hours)
            for (prayer in ATHAN_PRAYERS) {
                val data = app.inLanguage(language).athanComplication(
                    ComplicationType.SHORT_TEXT, R.string.next_athan, PrayerMoment(prayer, at("12:59")),
                )
                assertTrue(data.texts().toString(), data.texts().take(2).all { it.length <= 7 })
            }
        }
    }

    @Test
    fun `a tap opens the app, also from the placeholder`() {
        app.useWinterTimes { now }
        for (service in services) for (type in listOf(ComplicationType.SHORT_TEXT, ComplicationType.LONG_TEXT)) {
            val timeline = request(service, type)
            for (data in timeline.timelineEntries.map { it.complicationData } + timeline.defaultComplicationData) {
                assertEquals(MainActivity::class.java.name, shadowOf(data.tapAction!!).savedIntent.component!!.className)
            }
        }
    }

    @Test
    fun `the manifest and the services agree, and watch faces can list and ask them before the watch is unlocked`() {
        app.useWinterTimes { now }
        shadowOf(app.getSystemService(UserManager::class.java)).setUserUnlocked(false)
        val expected = mapOf(services[0] to ("Past athan" to "1:01"), services[1] to ("Next athan" to "3:19"))
        for ((service, nameAndPreview) in expected) {
            val info = app.packageManager.getServiceInfo(ComponentName(app as Application, service), PackageManager.GET_META_DATA)
            assertEquals(nameAndPreview.first, info.loadLabel(app.packageManager))
            assertTrue(info.directBootAware && info.exported && info.icon != 0)
            assertEquals("com.google.android.wearable.permission.BIND_COMPLICATION_PROVIDER", info.permission)
            val types = info.metaData.getString("android.support.wearable.complications.SUPPORTED_TYPES")!!.split(",")
                .map(ComplicationType::valueOf)
            assertEquals(listOf(ComplicationType.SHORT_TEXT, ComplicationType.LONG_TEXT), types)
            for (type in types) {
                assertEquals(type, request(service, type).defaultComplicationData.type)
                val preview = Robolectric.buildService(service).create().get().getPreviewData(type)
                assertEquals(type, preview.type)
                assertTrue(nameAndPreview.second in preview.texts()[1])
            }
        }
    }
}

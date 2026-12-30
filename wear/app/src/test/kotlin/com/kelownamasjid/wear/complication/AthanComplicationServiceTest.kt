package com.kelownamasjid.wear.complication

import android.app.Application
import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Parcel
import android.os.UserManager
import android.provider.Settings
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationText
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.RangedValueComplicationData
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
    private val services = listOf(PastAthanService::class.java, NextAthanService::class.java, AthanCountdownService::class.java)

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

    /** Written by the watch face, so in the language of the watch. */
    private fun ComplicationText?.string() = this!!.getTextAt(app.resources, now).toString()

    /** Title, text, and what a screen reader says. */
    private fun ComplicationData.texts() = when (this) {
        is ShortTextComplicationData -> listOf(title, text, contentDescription)
        is LongTextComplicationData -> listOf(title, text, contentDescription)
        is RangedValueComplicationData -> listOf(title, text, contentDescription)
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

    private fun countdownAt(time: String, type: ComplicationType = ComplicationType.RANGED_VALUE): List<String> {
        now = at(time)
        return request(AthanCountdownService::class.java, type).shownAt(now).texts()
    }

    @Test
    fun `counts down to the next athan`() {
        app.useWinterTimes { now }
        assertEquals(listOf("Asr", "1h 24m", "Countdown to athan: Asr in 1h 24m"), countdownAt("13:55"))
        assertEquals(listOf("Asr", "1h 24m"), countdownAt("13:55", ComplicationType.SHORT_TEXT).take(2))
        assertEquals(listOf("Countdown to athan", "Asr in 1h 24m"), countdownAt("13:55", ComplicationType.LONG_TEXT).take(2))
        assertEquals(listOf("Asr", "1m"), countdownAt("15:18:59").take(2))
        assertEquals(listOf("Maghrib", "1h 46m"), countdownAt("15:19").take(2))
        assertEquals("after Isha", listOf("Fajr", "11h 57m"), countdownAt("19:00").take(2))
        assertEquals("after midnight", listOf("Fajr", "6h 57m"), countdownAt("2026-12-31T00:00").take(2))
        assertEquals("on Fridays", listOf("Duhr", "1h 1m"), countdownAt("2027-01-01T12:00").take(2))
        assertEquals("not Jumuah", listOf("Asr", "2h 9m"), countdownAt("2027-01-01T13:10").take(2))
    }

    @Test
    fun `counts down by itself with what the watch face got at the last athan`() {
        app.useWinterTimes { now }
        now = at("18:44")
        val timeline = request(AthanCountdownService::class.java, ComplicationType.RANGED_VALUE)
        for ((time, text) in mapOf(
            "18:44" to "Fajr 12h 13m", "2026-12-31T06:56" to "Fajr 1m", "2026-12-31T06:57" to "Duhr 6h 4m",
        )) {
            now = at(time)
            assertEquals(text, timeline.shownAt(now).texts().take(2).joinToString(" "))
        }
        now = at("18:50")
        assertEquals("without timelines", "Fajr 12h 7m", timeline.defaultComplicationData.texts().take(2).joinToString(" "))
    }

    @Test
    fun `the ring fills up from the last athan to the next`() {
        app.useWinterTimes { now }
        fun ring(time: String, isOldWatchFace: Boolean = false): Float {
            now = at(time)
            val timeline = request(AthanCountdownService::class.java, ComplicationType.RANGED_VALUE)
            val data = if (isOldWatchFace) timeline.defaultComplicationData else timeline.shownAt(now)
            return (data as RangedValueComplicationData).also { assertEquals(0f to 100f, it.min to it.max) }.value
        }
        for (isOldWatchFace in listOf(false, true)) {
            assertEquals(0f, ring("13:01", isOldWatchFace))
            assertEquals(50f, ring("14:11", isOldWatchFace))
            assertEquals(95f, ring("15:18:59", isOldWatchFace))
            assertEquals(0f, ring("15:19", isOldWatchFace))
        }
    }

    @Test
    fun `in Arabic the countdown has hours and minutes too`() {
        RuntimeEnvironment.setQualifiers("+ar")
        app.useWinterTimes { now }
        assertEquals(listOf("العصر", "بعد 1:24", "الوقت المتبقي للأذان: العصر بعد 1:24"), countdownAt("13:55"))
        assertEquals("العصر بعد 1:24", countdownAt("13:55", ComplicationType.LONG_TEXT)[1])
        assertEquals("بعد 0:01", countdownAt("15:18:59")[1])
    }

    @Test
    fun `the timeline is small enough to send`() {
        app.useWinterTimes { now }
        val timeline = request(AthanCountdownService::class.java, ComplicationType.RANGED_VALUE)
        val parcel = Parcel.obtain()
        for (entry in timeline.timelineEntries) parcel.writeParcelable(entry.complicationData.asWireComplicationData(), 0)
        assertTrue("${parcel.dataSize()} bytes", parcel.dataSize() < 200_000)
        parcel.recycle()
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
        val ring = request(AthanCountdownService::class.java, ComplicationType.RANGED_VALUE)
        assertEquals(listOf("Athan", "--:--"), ring.shownAt(at("2027-01-05T12:00")).texts().take(2))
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
        val expected = mapOf(services[0] to ("Past athan" to "1:01"), services[1] to ("Next athan" to "3:19"), services[2] to ("Countdown to athan" to "1h 24m"))
        for ((service, nameAndPreview) in expected) {
            val info = app.packageManager.getServiceInfo(ComponentName(app as Application, service), PackageManager.GET_META_DATA)
            assertEquals(nameAndPreview.first, info.loadLabel(app.packageManager))
            assertTrue(info.directBootAware && info.exported && info.icon != 0)
            assertEquals("com.google.android.wearable.permission.BIND_COMPLICATION_PROVIDER", info.permission)
            val types = info.metaData.getString("android.support.wearable.complications.SUPPORTED_TYPES")!!.split(",")
                .map(ComplicationType::valueOf)
            val texts = listOf(ComplicationType.SHORT_TEXT, ComplicationType.LONG_TEXT)
            assertEquals(if (service == services[2]) listOf(ComplicationType.RANGED_VALUE) + texts else texts, types)
            for (type in types) {
                assertEquals(type, request(service, type).defaultComplicationData.type)
                val preview = Robolectric.buildService(service).create().get().getPreviewData(type)
                assertEquals(type, preview.type)
                assertTrue(nameAndPreview.second in preview.texts()[1])
            }
        }
    }
}

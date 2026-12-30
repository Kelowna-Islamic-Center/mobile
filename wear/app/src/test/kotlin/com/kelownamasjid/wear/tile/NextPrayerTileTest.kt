package com.kelownamasjid.wear.tile

import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.children
import androidx.wear.protolayout.ActionBuilders.LaunchAction
import androidx.wear.protolayout.DeviceParametersBuilders.DeviceParameters
import androidx.wear.protolayout.LayoutElementBuilders.Box
import androidx.wear.protolayout.LayoutElementBuilders.Layout
import androidx.wear.protolayout.ProtoLayoutScope
import androidx.wear.protolayout.TimelineBuilders.Timeline
import androidx.wear.protolayout.expression.DynamicBuilders.DynamicInstant
import androidx.wear.protolayout.expression.VersionBuilders.VersionInfo
import androidx.wear.tiles.RequestBuilders.TileRequest
import androidx.wear.tiles.renderer.TileRenderer
import androidx.wear.tiles.testing.TestTileClient
import androidx.wear.tiles.timeline.TilesTimelineCache
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.DEC_30
import com.kelownamasjid.wear.alerts.WINTER_TIMES
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.saveTimes
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.PrayerApi
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.roundScreenshots
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper

private val NEW_VERSION = VersionInfo.Builder().setMajor(1).setMinor(200).build()
private val OLD_VERSION = VersionInfo.Builder().setMajor(1).setMinor(100).build()

@RunWith(RobolectricTestRunner::class)
class NextPrayerTileTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private var now = at("13:55")

    private val scope = ProtoLayoutScope()

    /** Picks the layout for [time] like the watch does. */
    private fun Timeline.layoutAt(time: String): Layout =
        TilesTimelineCache(this).findTileTimelineEntryForTime(at(time).toEpochMilli())!!.layout!!

    /** Asks the service like the watch does. */
    private fun request(version: VersionInfo = NEW_VERSION): Timeline {
        val device = DeviceParameters.Builder().setRendererSchemaVersion(version).build()
        val request = TileRequest.Builder().setDeviceConfiguration(device).build()
        val tile = TestTileClient(NextPrayerTileService(), Runnable::run).requestTile(request)
        ShadowLooper.idleMainLooper()
        assertTrue("answers at once", tile.isDone)
        return tile.get().tileTimeline!!
    }

    private fun layoutAt(time: String) = request().layoutAt(time)

    private fun spokenAt(time: String) = root(layoutAt(time)).modifiers!!.semantics!!.contentDescription!!.value

    private fun assertSpoken(expected: String, time: String) = assertEquals(expected, spokenAt(time).substringBefore(". "))

    private fun root(layout: Layout) = layout.root as Box

    /** The countdown uses the time of the watch, so it gets one that stands still. */
    private fun stillLayoutAt(time: String) =
        app.tileTimeline(scope, app.appData, DynamicInstant.withSecondsPrecision(at(time))).layoutAt(time)

    private fun screenshots(name: String, time: String, fontScale: Float = 1f, layout: () -> Layout = { stillLayoutAt(time) }) =
        roundScreenshots(name, fontScale) {
            AndroidView(modifier = Modifier.fillMaxSize(), factory = { context -> context.show(layout()) })
        }

    private fun Context.show(layout: Layout) = FrameLayout(this).also { parent ->
        TileRenderer.Builder(this, Runnable::run) {}.build().inflateAsync(layout, scope.collectResources(), parent)
        ShadowLooper.idleMainLooper()
        assertEquals("drawn", 1, parent.childCount)
    }

    private fun View.texts(): List<String> = when (this) {
        is TextView -> listOf(text.toString())
        is ViewGroup -> children.toList().flatMap { it.texts() }
        else -> emptyList()
    }

    /** All texts from the top, without empty ones. */
    private fun shownAt(time: String, layout: Layout = stillLayoutAt(time)) = app.show(layout).texts().filter { it.isNotEmpty() }

    private fun signsAt(time: String): Int {
        fun View.signs(): Int = when (this) {
            is ImageView -> 1
            is ViewGroup -> children.sumOf { it.signs() }
            else -> 0
        }
        val isSpoken = "The times may be wrong" in spokenAt(time)
        return app.show(stillLayoutAt(time)).signs().also { assertEquals("spoken", it == 1, isSpoken) }
    }

    @Test
    fun `looks right`() {
        app.useWinterTimes { now }
        screenshots("tile", "13:55")
    }

    @Test
    fun `old times have a warning sign`() {
        app.useWinterTimes { now }
        now = at("2027-01-01T12:00")
        screenshots("tile-old-times", "2027-01-01T12:00")
    }

    @Test
    fun `an old watch shows only the time`() {
        app.useWinterTimes { now }
        val old = request(OLD_VERSION).layoutAt("13:55")
        val shown = shownAt("13:55", old)
        assertEquals(shownAt("13:55") - "in 1h 24m", shown)
        assertTrue("in 1h 24m" in shownAt("13:55"))
        screenshots("tile-old-watch", "13:55") { request(OLD_VERSION).layoutAt("13:55") }
    }

    @Test
    fun `counts down in whole minutes, across midnight too`() {
        app.useWinterTimes { now }
        fun countdown(time: String) = shownAt(time).single { it.startsWith("in ") || it.startsWith("بعد ") }
        assertEquals("in 1h 24m", countdown("13:55"))
        assertEquals("in 1h 24m", countdown("13:55:01"))
        assertEquals("in 1h 23m", countdown("13:56"))
        assertEquals("in 1h 0m", countdown("14:19"))
        assertEquals("in 59m", countdown("14:20"))
        assertEquals("in 1m", countdown("15:18:59"))
        assertEquals("in 1h 46m", countdown("15:19"))
        now = at("20:00")
        assertEquals("in 10h 57m", countdown("20:00"))
        assertEquals("in 6h 57m", countdown("2026-12-31T00:00"))
        app.data.settings.update { it.copy(language = Language.ARABIC) }
        assertEquals("بعد 10 س 57 د", countdown("20:00"))
    }

    @Test
    fun `the watch counts by itself`() {
        app.useWinterTimes { now }
        val next = Instant.now().plusSeconds(3 * 3600 - 30)
        val layout = app.nextPrayerLayout(
            scope, PrayerMoment(PrayerId.ASR, next), emptyList(), true, DynamicInstant.platformTimeWithSecondsPrecision(),
        )
        assertTrue("in 3h 0m" in shownAt("13:55", Layout.Builder().setRoot(layout).build()))
    }

    @Test
    fun `shows the five times of the day, with Jumuah on Fridays`() {
        app.saveTimes(WINTER_TIMES + (PrayerId.FAJR to "06:50"))
        app.useData(AppData(app, PrayerApi("http://127.0.0.1:1")) { now })
        now = at("2026-12-31T20:00")
        fun day(time: String) = shownAt(time).takeLast(10).chunked(2).map { it.joinToString(" ") }
        val thursday = listOf("Fajr 6:50", "Duhr 1:01", "Asr 3:19", "Maghrib 5:05", "Isha 6:44")
        assertEquals(thursday, day("2026-12-31T23:59:59"))
        assertEquals(thursday.map { if ("Duhr" in it) "Jumuah 1:30" else it }, day("2027-01-01T00:00"))
        assertEquals(thursday, day("2027-01-02T00:00"))
    }

    @Test
    fun `starts on the right in Arabic, on an English watch too`() {
        app.useWinterTimes { now }
        val english = shownAt("13:55")
        assertEquals(listOf("Fajr", "Duhr", "Asr"), listOf(3, 5, 7).map(english::get))
        app.data.settings.update { it.copy(language = Language.ARABIC) }
        val arabic = shownAt("13:55")
        assertEquals(listOf("العصر", "الظهر", "الفجر"), listOf(3, 5, 7).map(arabic::get))
    }

    @Test
    fun `an Isha after midnight stays in the list of the evening before`() {
        app.saveTimes(WINTER_TIMES + mapOf(PrayerId.FAJR to "03:10", PrayerId.ISHA to "00:10"))
        now = at("2026-12-31T23:00")
        app.useData(AppData(app, PrayerApi("http://127.0.0.1:1")) { now })
        // Friday, but the list is still Thursday's
        assertTrue("Duhr" in shownAt("2027-01-01T00:09:59"))
        assertTrue("Jumuah" in shownAt("2027-01-01T00:10"))
    }

    @Test
    fun `warns only when the times are not the right ones for the day`() {
        app.useWinterTimes { now }
        assertEquals(0, signsAt("13:55"))
        assertEquals("tomorrow's times, saved today", 0, signsAt("2026-12-31T23:59:59"))
        assertEquals("a day later without a connection", 1, signsAt("2027-01-01T00:00"))
        app.data.settings.update { it.copy(calculationMethod = CalculationMethod.HANBALI) }
        assertEquals("times of the other calculation", 1, signsAt("13:55"))
        app.data.settings.update { it.copy(calculationMethod = CalculationMethod.HANAFI) }
        assertEquals(0, signsAt("13:55"))
    }

    @Test
    fun `the timeline is small enough to send`() {
        app.useWinterTimes { now }
        val proto = Timeline::class.java.getMethod("toProto").invoke(request())!!
        val size = proto.javaClass.getMethod("getSerializedSize").invoke(proto) as Int
        assertTrue("$size bytes", size < 100_000)
    }

    // Before Android 14 large letters grow the most
    @Config(sdk = [33])
    @Test
    fun `the longest name and time fit with large letters`() {
        app.saveTimes(WINTER_TIMES + (PrayerId.JUMUAH to "12:48"))
        app.useData(AppData(app, PrayerApi("http://127.0.0.1:1")) { now })
        screenshots("tile-large-letters", "2027-01-01T12:00", fontScale = 1.24f)
    }

    @Test
    fun `without times it asks to open the app`() {
        app.useData(AppData(app, PrayerApi("http://127.0.0.1:1")) { now })
        assertEquals("Open the app to update the prayer times", spokenAt("13:55"))
        screenshots("tile-no-times", "13:55", fontScale = 1.24f)
    }

    @Test
    fun `changes at the prayer by itself, and shows Jumuah on Fridays`() {
        app.useWinterTimes { now }
        assertSpoken("Next prayer: Asr, 3:19 PM", "15:18:59")
        assertSpoken("Next prayer: Maghrib, 5:05 PM", "15:19")
        assertSpoken("Next prayer: Jumuah, 1:30 PM", "2027-01-01T13:29:59")
        assertEquals("Open the app to update the prayer times", spokenAt("2027-01-03T12:00"))
    }

    @Test
    fun `uses the app's language and the watch's 24 hours`() {
        app.useWinterTimes { now }
        app.data.settings.update { it.copy(language = Language.ARABIC) }
        assertSpoken("الصلاة القادمة: العصر، 3:19 م", "13:55")
        Settings.System.putString(app.contentResolver, Settings.System.TIME_12_24, "24")
        assertSpoken("الصلاة القادمة: العصر، 15:19", "13:55")
    }

    @Test
    fun `a tap opens the app`() {
        app.useWinterTimes { now }
        for (time in listOf("13:55", "2027-01-03T12:00")) {
            val action = root(layoutAt(time)).modifiers!!.clickable!!.onClick as LaunchAction
            val activity = ComponentName(action.androidActivity!!.packageName, action.androidActivity!!.className)
            assertEquals(ComponentName(app, MainActivity::class.java), activity)
            assertTrue(app.packageManager.getActivityInfo(activity, 0).exported)
        }
    }
}

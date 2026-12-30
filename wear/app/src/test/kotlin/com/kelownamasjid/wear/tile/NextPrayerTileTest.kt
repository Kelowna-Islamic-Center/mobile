package com.kelownamasjid.wear.tile

import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.widget.FrameLayout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import androidx.wear.protolayout.ActionBuilders.LaunchAction
import androidx.wear.protolayout.LayoutElementBuilders.Box
import androidx.wear.protolayout.LayoutElementBuilders.Layout
import androidx.wear.protolayout.ResourceBuilders.Resources
import androidx.wear.tiles.RequestBuilders.TileRequest
import androidx.wear.tiles.renderer.TileRenderer
import androidx.wear.tiles.testing.TestTileClient
import androidx.wear.tiles.timeline.TilesTimelineCache
import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.WINTER_TIMES
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.saveTimes
import com.kelownamasjid.wear.alerts.useWinterTimes
import com.kelownamasjid.wear.data.AppData
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.PrayerApi
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.roundScreenshots
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper

@RunWith(RobolectricTestRunner::class)
class NextPrayerTileTest {
    private val app = RuntimeEnvironment.getApplication() as PrayerTimesApp
    private var now = at("13:55")

    /** Asks the service like the watch does, and picks the layout for [time] like the watch does. */
    private fun layoutAt(time: String): Layout {
        val tile = TestTileClient(NextPrayerTileService(), Runnable::run).requestTile(TileRequest.Builder().build())
        ShadowLooper.idleMainLooper()
        assertTrue("answers at once", tile.isDone)
        return TilesTimelineCache(tile.get().tileTimeline!!).findTileTimelineEntryForTime(at(time).toEpochMilli())!!.layout!!
    }

    private fun spokenAt(time: String) = root(layoutAt(time)).modifiers!!.semantics!!.contentDescription!!.value

    private fun root(layout: Layout) = layout.root as Box

    private fun screenshots(name: String, time: String, fontScale: Float = 1f) = roundScreenshots(name, fontScale) {
        AndroidView(modifier = Modifier.fillMaxSize(), factory = { context -> context.show(layoutAt(time)) })
    }

    private fun Context.show(layout: Layout) = FrameLayout(this).also { parent ->
        TileRenderer.Builder(this, Runnable::run) {}.build()
            .inflateAsync(layout, Resources.Builder().build(), parent)
        ShadowLooper.idleMainLooper()
        assertEquals("drawn", 1, parent.childCount)
    }

    @Test
    fun `looks right`() {
        app.useWinterTimes { now }
        screenshots("tile", "13:55")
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
        assertEquals("Next prayer: Asr, 3:19 PM", spokenAt("15:18:59"))
        assertEquals("Next prayer: Maghrib, 5:05 PM", spokenAt("15:19"))
        assertEquals("Next prayer: Jumuah, 1:30 PM", spokenAt("2027-01-01T13:29:59"))
        assertEquals("Open the app to update the prayer times", spokenAt("2027-01-03T12:00"))
    }

    @Test
    fun `uses the app's language and the watch's 24 hours`() {
        app.useWinterTimes { now }
        app.data.settings.update { it.copy(language = Language.ARABIC) }
        assertEquals("الصلاة القادمة: العصر، 3:19 م", spokenAt("13:55"))
        Settings.System.putString(app.contentResolver, Settings.System.TIME_12_24, "24")
        assertEquals("الصلاة القادمة: العصر، 15:19", spokenAt("13:55"))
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

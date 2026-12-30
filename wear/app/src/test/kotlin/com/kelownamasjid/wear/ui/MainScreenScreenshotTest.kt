package com.kelownamasjid.wear.ui

import com.kelownamasjid.wear.PrayerTimesApp
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.alerts.useWinterTimes
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class MainScreenScreenshotTest {
    @Test
    fun mainScreen() {
        (RuntimeEnvironment.getApplication() as PrayerTimesApp).useWinterTimes { at("13:55") }
        roundScreenshots("main") { MainScreen() }
    }
}

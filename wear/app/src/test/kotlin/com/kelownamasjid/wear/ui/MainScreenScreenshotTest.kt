package com.kelownamasjid.wear.ui

import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class MainScreenScreenshotTest {
    @Test
    fun mainScreen() = roundScreenshots("main") { MainScreen() }
}

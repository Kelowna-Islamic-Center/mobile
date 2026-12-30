package com.kelownamasjid.wear.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import com.github.takahirom.roborazzi.RoborazziOptions
import com.github.takahirom.roborazzi.captureRoboImage
import com.dropbox.differ.SimpleImageComparator
import com.kelownamasjid.wear.ui.theme.PrayerTimesTheme
import org.junit.runners.model.MultipleFailureException
import org.robolectric.RuntimeEnvironment

/** 396 and 450 pixels: the 40 mm and 44 mm watch. */
private val SIZES = mapOf("small" to 198, "large" to 225)
private val LANGUAGES = listOf("en", "ar")

private val OPTIONS = RoborazziOptions(
    // Every pixel counts, but letter edges may differ slightly between computers
    compareOptions = RoborazziOptions.CompareOptions(
        changeThreshold = 0f,
        imageComparator = SimpleImageComparator(maxDistance = 0.05f),
    ),
    recordOptions = RoborazziOptions.RecordOptions(applyDeviceCrop = true),
)

/**
 * Compares [content] with src/test/screenshots/<name>-<size>-<language>.png,
 * or records those pictures, on both watch sizes and in both languages.
 */
fun roundScreenshots(name: String, fontScale: Float = 1f, content: @Composable () -> Unit) {
    val failures = mutableListOf<Throwable>()
    for ((size, dp) in SIZES) {
        for (language in LANGUAGES) {
            RuntimeEnvironment.setQualifiers("$language-w${dp}dp-h${dp}dp-small-notlong-round-watch-xhdpi")
            RuntimeEnvironment.setFontScale(fontScale)
            // Collected, so that one run shows every picture that changed
            runCatching {
                captureRoboImage("$name-$size-$language.png", OPTIONS) {
                    // Black like the window of the app
                    Box(Modifier.fillMaxSize().background(Color.Black)) { InAppLanguage { PrayerTimesTheme(content) } }
                }
            }.onFailure(failures::add)
        }
    }
    MultipleFailureException.assertEmpty(failures)
}

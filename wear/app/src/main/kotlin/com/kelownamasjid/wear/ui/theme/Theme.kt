package com.kelownamasjid.wear.ui.theme

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.wear.compose.material3.ColorScheme
import androidx.wear.compose.material3.MaterialTheme
import com.kelownamasjid.wear.ui.WithDimmedState

private val Accent = Color(0xFF6FDD97)
private val Ring = Color(0xFF35C46D)
private val HighlightedRow = Color(0xFF0E5A30)
private val Card = Color(0xFF1E2621)
private val Text = Color(0xFFEEF3EE)
val WarningText = Color(0xFFFFC857)
val PastText = Color(0xFF8B978E)
val SettingValue = Color(0xFFA9DFBD)
val RingTrack = Color(0xFF1F2A23)
private val MutedText = Color(0xFFA3B0A6)

private val Colors = ColorScheme(
    primary = Accent,
    primaryDim = Ring,
    onPrimary = Color.Black,
    primaryContainer = HighlightedRow,
    onPrimaryContainer = Color.White,
    surfaceContainer = Card,
    onSurface = Text,
    onSurfaceVariant = MutedText,
    outline = MutedText,
    background = Color.Black,
    onBackground = Text,
)

/** For all screens. Also tells them when the display is dimmed. */
@Composable
fun PrayerTimesTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = Colors) { WithDimmedState(content) }
}

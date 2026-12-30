package com.kelownamasjid.wear.ui

import android.os.Build
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.wear.compose.foundation.AmbientMode
import androidx.wear.compose.foundation.LocalAmbientModeManager
import androidx.wear.compose.foundation.rememberAmbientModeManager

/**
 * Lets [isDimmed] know when the watch dims its display. From Wear OS 6 on, the app stays visible then.
 * Not on older versions: they show a blurred picture instead, and may not have the classes that this needs.
 */
@Composable
fun WithDimmedState(content: @Composable () -> Unit) {
    if (canStayVisible) {
        CompositionLocalProvider(LocalAmbientModeManager provides rememberAmbientModeManager(), content = content)
    } else {
        content()
    }
}

/** Whether the watch saves battery with a dimmed display that changes only about once a minute. */
@Composable
fun isDimmed(): Boolean = LocalAmbientModeManager.current?.currentAmbientMode is AmbientMode.Ambient

private val canStayVisible by lazy {
    Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA && hasClass("com.google.wear.services.ambient.AmbientManager")
}

/** The class is a part of the watch, not of the app. */
private fun hasClass(name: String): Boolean = try {
    Class.forName(name)
    true
} catch (_: ClassNotFoundException) {
    false
}

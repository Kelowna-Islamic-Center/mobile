package com.kelownamasjid.wear.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.wear.compose.foundation.AmbientMode
import androidx.wear.compose.foundation.AmbientModeManager
import kotlinx.coroutines.CompletableDeferred

/** Robolectric doesn't have the part of Wear OS that dims the display. */
class FakeAmbientMode(isDimmed: Boolean = false) : AmbientModeManager {
    private var nextTick = CompletableDeferred<Unit>()

    var isDimmed by mutableStateOf(isDimmed)

    override val currentAmbientMode: AmbientMode
        get() = if (isDimmed) AmbientMode.Ambient(isBurnInProtectionRequired = true, isLowBitAmbientSupported = false) else AmbientMode.Interactive

    override suspend fun withAmbientTick(block: () -> Unit) {
        nextTick.await()
        block()
    }

    fun tick() {
        val tick = nextTick
        nextTick = CompletableDeferred()
        tick.complete(Unit)
    }
}

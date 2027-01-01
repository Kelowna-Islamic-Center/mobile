package com.kelownamasjid.wear.ui.main

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.LifecycleStartEffect
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.wear.compose.foundation.AmbientTickEffect
import androidx.wear.compose.foundation.LocalAmbientModeManager
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.isDimmed
import java.time.Instant
import kotlinx.coroutines.delay

/**
 * The current time, renewed whenever the main screen must change while it shows.
 * A delay alone isn't enough: it stands still while the processor sleeps, also with the app on a dimmed display.
 */
@Composable
fun currentTime(timetable: Timetable): Instant {
    val context = LocalContext.current
    val clock = context.appData.now
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val isDimmed = isDimmed()
    var now by remember { mutableStateOf(clock()) }
    val renew = remember(clock) { { now = clock() } }

    LifecycleStartEffect(context, renew) {
        renew()
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = renew()
        }
        ContextCompat.registerReceiver(context, receiver, CLOCK_CHANGES, ContextCompat.RECEIVER_NOT_EXPORTED)
        onStopOrDispose { context.unregisterReceiver(receiver) }
    }
    // After raising the wrist the app was often only paused
    LifecycleResumeEffect(renew) {
        renew()
        onPauseOrDispose {}
    }
    LocalAmbientModeManager.current?.AmbientTickEffect(renew)
    LaunchedEffect(isDimmed) { renew() }

    // Starts again with every new time, so the wait is always up to date
    LaunchedEffect(lifecycle, timetable, now, isDimmed) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            delay(millisUntilChange(now, timetable.nextPrayer(now)?.at, withSeconds = !isDimmed))
            renew()
        }
    }
    return now
}

private val CLOCK_CHANGES = IntentFilter().apply {
    addAction(Intent.ACTION_TIME_TICK)
    addAction(Intent.ACTION_TIME_CHANGED)
    addAction(Intent.ACTION_TIMEZONE_CHANGED)
}

package com.kelownamasjid.wear.ui.main

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnState
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.ScrollIndicator
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.Page
import com.kelownamasjid.wear.ui.ProblemButton
import com.kelownamasjid.wear.ui.rememberAlertProblems
import com.kelownamasjid.wear.ui.settings.settingsEntries
import java.time.Instant
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** The next prayer on the whole screen, below it the times of the day and the settings. */
@Composable
fun MainScreen(
    openPage: (Page) -> Unit,
    listState: TransformingLazyColumnState = rememberTransformingLazyColumnState(),
) {
    val data = LocalContext.current.appData
    val days by data.prayerTimes.days.collectAsStateWithLifecycle()
    val isUpdating by data.prayerTimes.isUpdating.collectAsStateWithLifecycle()
    val settings by data.settings.flow.collectAsStateWithLifecycle()
    val timetable = remember(days) { Timetable(days) }
    val now = currentTime(timetable)
    val state = remember(timetable, now) { MainState(timetable, now) }
    val problems = rememberAlertProblems()
    val scope = rememberCoroutineScope()
    val isListShown by remember(listState) { derivedStateOf { listState.anchorItemIndex > 0 } }

    ScreenScaffold(
        scrollState = listState,
        // It would cover the ring
        scrollIndicator = { if (isListShown) ScrollIndicator(listState, Modifier.align(Alignment.CenterEnd)) },
    ) { padding ->
        val side = Modifier.padding(horizontal = padding.calculateStartPadding(LocalLayoutDirection.current))
        BoxWithConstraints {
            val wholeScreen = Modifier.height(maxHeight)
            TransformingLazyColumn(
                state = listState,
                contentPadding = PaddingValues(bottom = padding.calculateBottomPadding()),
            ) {
                item {
                    if (state.next != null) {
                        NextPrayer(state.next, state.progress, now, wholeScreen)
                    } else {
                        NoTimes(isUpdating, onRetry = { scope.launch { data.prayerTimes.updateIfNeeded() } }, wholeScreen)
                    }
                }
                if (state.rows.isNotEmpty()) {
                    item { ListTitle(state, isUpdating, settings.calculationMethod) }
                    items(state.rows.size) { TimeRow(state.rows[it]) }
                }
                if (settings.athans.isNotEmpty() || settings.reminders.isNotEmpty()) {
                    items(problems.size) { ProblemButton(problems[it], side) }
                }
                settingsEntries(settings, openPage, side)
            }
        }
    }
}

/** The current time, renewed whenever the screen must change while it shows. */
@Composable
private fun currentTime(timetable: Timetable): Instant {
    val clock = LocalContext.current.appData.now
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var now by remember { mutableStateOf(clock()) }
    LaunchedEffect(lifecycle, timetable) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                now = clock()
                delay(millisUntilChange(now, timetable.nextPrayer(now)?.at))
            }
        }
    }
    return now
}

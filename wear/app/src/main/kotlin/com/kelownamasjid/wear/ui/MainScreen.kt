package com.kelownamasjid.wear.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnState
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.KelownaTime
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.test.rememberTestAlerts
import com.kelownamasjid.wear.ui.test.testAlertItems
import java.time.Instant
import kotlinx.coroutines.delay

/** The next athan, today's times, and the test page below them. */
@Composable
fun MainScreen(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) {
    val context = LocalContext.current
    val now = currentMinute()
    val days by context.appData.prayerTimes.days.collectAsStateWithLifecycle()
    val timetable = remember(days) { Timetable(days) }
    val next = timetable.nextAthan(now)
    val today = timetable.listFor(KelownaTime.date(now))
    val tests = rememberTestAlerts()

    ScreenScaffold(scrollState = listState) { padding ->
        TransformingLazyColumn(state = listState, contentPadding = padding) {
            item {
                ListHeader {
                    Text(
                        text = next?.let {
                            stringResource(R.string.prayer_and_time, stringResource(it.prayer.nameId), context.formatTime(it.at))
                        } ?: stringResource(R.string.no_times),
                        color = MaterialTheme.colorScheme.primary,
                    )
                }
            }
            items(today.size) { TimeRow(today[it]) }
            testAlertItems(tests)
        }
    }
}

@Composable
private fun TimeRow(moment: PrayerMoment) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(stringResource(moment.prayer.nameId))
        Text(LocalContext.current.formatTime(moment.at))
    }
}

/** The current time, renewed at the start of every minute while the screen shows. */
@Composable
private fun currentMinute(): Instant {
    val clock = LocalContext.current.appData.now
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var now by remember { mutableStateOf(clock()) }
    LaunchedEffect(lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                now = clock()
                delay(60_000 - now.toEpochMilli() % 60_000)
            }
        }
    }
    return now
}

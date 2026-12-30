package com.kelownamasjid.wear.ui.settings

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnItemScope
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnState
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.Pause
import com.kelownamasjid.wear.data.PauseLength
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.formatPauseEnd
import com.kelownamasjid.wear.ui.main.currentTime
import java.time.Instant

/** Opens [PausePage]. Shows until when the alerts are paused. */
@Composable
fun TransformingLazyColumnItemScope.PauseButton(end: Instant?, now: Instant, onClick: () -> Unit, modifier: Modifier) =
    SettingButton(
        title = stringResource(R.string.pause_alerts),
        value = end?.let { stringResource(R.string.paused_until, LocalContext.current.formatPauseEnd(it, now)) }
            ?: stringResource(R.string.not_paused),
        onClick = onClick,
        modifier = modifier,
    )

/** Every choice counts at once and ends with [onDone]. */
@Composable
fun PausePage(onDone: () -> Unit, listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) {
    val clock = LocalContext.current.appData.now
    val now = currentTime(remember { Timetable(emptyList()) })
    SettingsPage(R.string.pause_alerts, listState) { settings, change ->
        fun choose(pause: Pause?) {
            change { it.copy(pause = pause) }
            onDone()
        }
        settings.pauseEnd(now)?.let { end ->
            item { Note(stringResource(R.string.alerts_paused_until, LocalContext.current.formatPauseEnd(end, now))) }
            item { ActionButton(stringResource(R.string.resume_now)) { choose(null) } }
        }
        items(PauseLength.entries.size) { index ->
            val length = PauseLength.entries[index]
            ActionButton(stringResource(length.nameId)) { choose(length.startingAt(clock())) }
        }
    }
}

package com.kelownamasjid.wear.ui.test

import android.content.Context
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnItemScope
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnScope
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnState
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.alerts.Alert
import com.kelownamasjid.wear.alerts.AlertKind
import com.kelownamasjid.wear.alerts.AlertProblem
import com.kelownamasjid.wear.alerts.AlertResult
import com.kelownamasjid.wear.alerts.AlertService
import com.kelownamasjid.wear.alerts.LoggedAlert
import com.kelownamasjid.wear.alerts.alerts
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.ui.EdgeCard
import com.kelownamasjid.wear.ui.ProblemButton
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.nameId
import com.kelownamasjid.wear.ui.rememberAlertProblems
import java.time.Duration

/** Tries out the alerts, and shows how late the last ones were. */
@Composable
fun TestAlertScreen(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) {
    val tests = rememberTestAlerts()
    ScreenScaffold(scrollState = listState) { padding ->
        TransformingLazyColumn(state = listState, contentPadding = padding) { testAlertItems(tests) }
    }
}

class TestAlerts(
    private val context: Context,
    val problems: List<AlertProblem>,
    val next: Alert?,
    val log: List<LoggedAlert>,
) {
    fun athanNow() = start(AlertKind.ATHAN, Duration.ZERO)

    fun reminderNow() =
        start(AlertKind.REMINDER, Duration.ofMinutes(context.appData.settings.current.minutesBefore.toLong()))

    fun athanIn(minutes: Long) = context.alerts.addTest(prayer(), Duration.ofMinutes(minutes))

    private fun start(kind: AlertKind, lead: Duration) {
        val now = context.appData.now()
        AlertService.start(context, Alert(kind, prayer(), athanAt = now + lead, trigger = now, isTest = true))
    }

    private fun prayer(): PrayerId {
        val data = context.appData
        return Timetable(data.prayerTimes.days.value).nextAthan(data.now())?.prayer ?: PrayerId.FAJR
    }
}

@Composable
private fun rememberTestAlerts(): TestAlerts {
    val context = LocalContext.current
    val plan by context.alerts.plan.collectAsStateWithLifecycle()
    val log by context.alerts.log.entries.collectAsStateWithLifecycle()
    return TestAlerts(context, rememberAlertProblems(), plan.firstOrNull(), log)
}

private fun TransformingLazyColumnScope.testAlertItems(tests: TestAlerts) {
    item { ListHeader { Text(stringResource(R.string.test_alert)) } }
    items(tests.problems.size) { ProblemButton(tests.problems[it]) }
    item { TestButton(R.string.athan_now, tests::athanNow) }
    item { TestButton(R.string.reminder_now, tests::reminderNow) }
    item { TestButton(R.string.athan_in_1_minute) { tests.athanIn(1) } }
    item { TestButton(R.string.athan_in_15_minutes) { tests.athanIn(15) } }

    item { ListHeader { Text(stringResource(R.string.next_alert)) } }
    item { tests.next?.let { AlertRow(it, detail = null) } ?: Note(R.string.none) }

    item { ListHeader { Text(stringResource(R.string.last_alerts)) } }
    if (tests.log.isEmpty()) item { Note(R.string.none) }
    items(tests.log.size) { AlertRow(tests.log[it].alert, detail = outcome(tests.log[it])) }
}

@Composable
private fun TransformingLazyColumnItemScope.TestButton(text: Int, onClick: () -> Unit) = EdgeCard { card, transformation ->
    Button(onClick, card, colors = ButtonDefaults.filledTonalButtonColors(), transformation = transformation) {
        Text(stringResource(text))
    }
}

@Composable
private fun AlertRow(alert: Alert, detail: String?) {
    val context = LocalContext.current
    val kind = stringResource(if (alert.kind == AlertKind.ATHAN) R.string.athan else R.string.reminder)
    val lines = listOfNotNull(
        stringResource(R.string.prayer_and_time, stringResource(alert.prayer.nameId), context.formatTime(alert.trigger)),
        if (alert.isTest) stringResource(R.string.kind_test, kind) else kind,
        detail,
    )
    Text(lines.joinToString("\n"), Modifier.fillMaxWidth().padding(vertical = 4.dp), textAlign = TextAlign.Center)
}

@Composable
private fun outcome(entry: LoggedAlert): String {
    val delay = entry.delay ?: return stringResource(R.string.missed)
    // Milliseconds don't matter, but a clock that was set back in between must show
    val text = stringResource(R.string.delay_seconds, delay.seconds.toString())
    return if (entry.result == AlertResult.NOTIFICATION) stringResource(R.string.only_notification, text) else text
}

@Composable
private fun Note(text: Int) {
    Text(
        text = stringResource(text),
        modifier = Modifier.fillMaxWidth(),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        textAlign = TextAlign.Center,
    )
}

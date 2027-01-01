package com.kelownamasjid.wear.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnItemScope
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.alerts.AlertProblem
import com.kelownamasjid.wear.ui.theme.WarningText

/** What Android doesn't allow now. */
@Composable
fun rememberAlertProblems(): List<AlertProblem> {
    val context = LocalContext.current
    var problems by remember { mutableStateOf(AlertProblem.find(context)) }
    LifecycleResumeEffect(Unit) {
        // Back from the watch's settings, or from the question for the permission
        problems = AlertProblem.find(context)
        onPauseOrDispose {}
    }
    return problems
}

/** A warning that opens the setting for it. */
@Composable
fun TransformingLazyColumnItemScope.ProblemButton(problem: AlertProblem, modifier: Modifier = Modifier) = EdgeCard(modifier) { card, transformation ->
    val context = LocalContext.current
    Button(
        onClick = { problem.openSettings(context) },
        modifier = card,
        transformation = transformation,
        colors = ButtonDefaults.filledTonalButtonColors(contentColor = WarningText),
    ) {
        Text(
            stringResource(
                when (problem) {
                    AlertProblem.NOTIFICATIONS -> R.string.problem_notifications
                    AlertProblem.FULL_SCREEN -> R.string.problem_full_screen
                    AlertProblem.EXACT_ALARMS -> R.string.problem_exact_alarms
                },
            ),
        )
    }
}

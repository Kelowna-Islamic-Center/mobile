package com.kelownamasjid.wear.ui.main

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.ui.formatDate
import com.kelownamasjid.wear.ui.formatPauseEndBriefly
import com.kelownamasjid.wear.ui.settings.nameId
import java.time.Instant

/** The lines below the countdown. Null or empty for those that aren't needed at the moment. */
class InfoLines(val warning: List<String>, val pause: String?, val iftar: String?, val spokenIftar: String?) {
    val count = warning.size + listOfNotNull(pause, iftar).size
}

/** At most three lines: the warning comes first, then the pause, then iftar. */
@Composable
fun infoLines(state: MainState, now: Instant, isUpdating: Boolean, chosen: CalculationMethod): InfoLines {
    val context = LocalContext.current
    val warning = timesWarning(state, isUpdating, chosen).orEmpty()
    val pause = state.pauseEnd?.let { stringResource(R.string.alerts_paused_until, context.formatPauseEndBriefly(it, now)) }
    // While Maghrib is next, the large countdown is the one to iftar
    val iftar = state.iftar?.takeIf { !state.isIftarNext && (warning.isEmpty() || pause == null) }
        // Only the large countdown has seconds
        ?.let { timeLeft(now, it, withSeconds = false) }
    return InfoLines(
        warning = warning,
        pause = pause,
        iftar = iftar?.let { stringResource(R.string.iftar_in, countdownText(it)) },
        spokenIftar = iftar?.let { stringResource(R.string.iftar_in, context.speak(it)) },
    )
}

/** Says why the times aren't the right ones for today, and what to do. Null if they are right. */
@Composable
fun timesWarning(state: MainState, isUpdating: Boolean, chosen: CalculationMethod): List<String>? {
    val context = LocalContext.current
    val problem = state.timesFrom?.let { stringResource(R.string.times_from, context.formatDate(it)) }
        ?: otherMethod(state, chosen)?.let { stringResource(R.string.asr_still, stringResource(it.nameId)) }
        ?: return null
    return listOf(problem, stringResource(if (isUpdating) R.string.updating else R.string.connect_to_internet))
}

/** After the method was changed without a connection, the times stay as they were. */
@Composable
private fun otherMethod(state: MainState, chosen: CalculationMethod): CalculationMethod? =
    LocalContext.current.appData.prayerTimes.methodOf(state.date)?.takeIf { it != chosen }

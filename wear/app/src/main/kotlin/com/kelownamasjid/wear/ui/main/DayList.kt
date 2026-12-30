package com.kelownamasjid.wear.ui.main

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.ui.formatDate
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.formatWeekdayAndDate
import com.kelownamasjid.wear.ui.isDimmed
import com.kelownamasjid.wear.ui.nameId
import com.kelownamasjid.wear.ui.settings.nameId
import com.kelownamasjid.wear.ui.theme.PastText
import com.kelownamasjid.wear.ui.theme.WarningText

/** The date, or a warning if the times aren't the right ones for it. */
@Composable
fun ListTitle(state: MainState, isUpdating: Boolean, chosen: CalculationMethod) {
    val context = LocalContext.current
    val problem = state.timesFrom?.let { stringResource(R.string.times_from, context.formatDate(it)) }
        ?: otherMethod(state, chosen)?.let { stringResource(R.string.asr_still, stringResource(it.nameId)) }
    val action = stringResource(if (isUpdating) R.string.updating else R.string.connect_to_update)
    Text(
        text = problem?.let { "$it\n$action" } ?: context.formatWeekdayAndDate(state.date),
        // The round screen is narrow at the top
        modifier = Modifier.fillMaxWidth(0.72f).padding(top = 8.dp, bottom = 4.dp),
        color = if (problem != null) WarningText else MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 13.sp,
        textAlign = TextAlign.Center,
    )
}

/** After the method was changed without a connection, the times stay as they were. */
@Composable
private fun otherMethod(state: MainState, chosen: CalculationMethod): CalculationMethod? =
    LocalContext.current.appData.prayerTimes.methodOf(state.date)?.takeIf { it != chosen }

/** The small time at the top is the watch's own. It differs while travelling, or in winter with old zone data. */
@Composable
fun KelownaTimeNote() {
    Text(
        text = stringResource(R.string.kelowna_time_note),
        modifier = Modifier.fillMaxWidth(0.8f).padding(bottom = 4.dp),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        fontSize = 12.sp,
        textAlign = TextAlign.Center,
    )
}

/** Only an outline on a dimmed display, where bright areas cost battery. */
@Composable
private fun Modifier.highlight(): Modifier {
    val color = MaterialTheme.colorScheme.primaryContainer
    return if (isDimmed()) border(1.dp, color, CircleShape) else background(color, CircleShape)
}

@Composable
fun TimeRow(row: DayRow) {
    val isNext = row.status == RowStatus.NEXT
    val color = when (row.status) {
        RowStatus.PAST -> PastText
        RowStatus.NEXT -> MaterialTheme.colorScheme.onPrimaryContainer
        RowStatus.LATER -> MaterialTheme.colorScheme.onBackground
    }
    val weight = if (isNext) FontWeight.Bold else FontWeight.Normal
    val spokenState = stringResource(R.string.spoken_next_row)
    // Larger letters need more width
    val width = (0.77f * LocalDensity.current.fontScale).coerceAtMost(0.9f)
    Row(
        modifier = Modifier
            .fillMaxWidth(width)
            .then(if (isNext) Modifier.highlight() else Modifier)
            .heightIn(min = 25.dp)
            .padding(horizontal = 12.dp)
            .semantics(mergeDescendants = true) { if (isNext) stateDescription = spokenState },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(stringResource(row.moment.prayer.nameId), Modifier.weight(1f), color, fontSize = 15.sp, fontWeight = weight)
        Text(LocalContext.current.formatTime(row.moment.at), color = color, fontSize = 15.sp, fontWeight = weight)
    }
}

package com.kelownamasjid.wear.ui.alert

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.keepScreenOn
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.alerts.AlertKind
import com.kelownamasjid.wear.alerts.RunningAlert
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.nameId

/** What runs now, with a button that stops it. */
@Composable
fun AlertScreen(running: RunningAlert, onStop: () -> Unit) {
    val density = LocalDensity.current
    // Everything must fit without scrolling, and most of it is large already
    val limited = Density(density.density, density.fontScale.coerceAtMost(MAX_FONT_SCALE))
    CompositionLocalProvider(LocalDensity provides limited) {
        when (running.alert.kind) {
            AlertKind.ATHAN -> AthanScreen(running, onStop)
            AlertKind.REMINDER -> ReminderScreen(running, onStop)
        }
    }
}

@Composable
private fun AthanScreen(running: RunningAlert, onStop: () -> Unit) {
    val alert = running.alert
    Box(Modifier.fillMaxSize().keepScreenOn()) {
        AlertTexts(
            label = stringResource(R.string.time_for_athan),
            prayer = stringResource(alert.prayer.nameId),
            detail = LocalContext.current.formatTime(alert.athanAt),
            detailSize = 26,
            modifier = Modifier.fillMaxHeight(1 - STOP_HEIGHT),
        )
        Box(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .fillMaxHeight(STOP_HEIGHT)
                .clip(StopShape)
                .background(MaterialTheme.colorScheme.primary)
                .clickable(role = Role.Button, onClick = onStop),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = stringResource(R.string.stop),
                color = MaterialTheme.colorScheme.onPrimary,
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.padding(bottom = 6.dp),
            )
        }
    }
}

@Composable
private fun ReminderScreen(running: RunningAlert, onStop: () -> Unit) {
    val minutes = running.minutesLeft
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        AlertTexts(
            label = stringResource(R.string.reminder),
            prayer = stringResource(running.alert.prayer.nameId),
            detail = pluralStringResource(R.plurals.in_minutes, minutes, minutes.toString()),
            detailSize = 20,
            modifier = Modifier.fillMaxHeight(REMINDER_TEXT_HEIGHT),
        )
        Spacer(Modifier.height(6.dp))
        Button(
            onClick = onStop,
            colors = ButtonDefaults.filledTonalButtonColors(),
            modifier = Modifier.height(40.dp),
        ) {
            Text(stringResource(R.string.ok), fontSize = 16.sp, modifier = Modifier.padding(horizontal = 10.dp))
        }
    }
}

@Composable
private fun AlertTexts(label: String, prayer: String, detail: String, detailSize: Int, modifier: Modifier) {
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        // Pushes the texts down, where the round screen is wider
        Spacer(Modifier.weight(1f))
        Line(label, MaterialTheme.colorScheme.onSurfaceVariant, size = 14, height = 20)
        Line(prayer, MaterialTheme.colorScheme.primary, size = 34, height = 46, FontWeight.Bold)
        Line(detail, MaterialTheme.colorScheme.onBackground, detailSize, height = 36, FontWeight.Medium)
        Spacer(Modifier.weight(0.9f))
    }
}

/** The [height] is fixed, because Arabic letters would take more and push the first line out of the round screen. */
@Composable
private fun Line(text: String, color: Color, size: Int, height: Int, weight: FontWeight = FontWeight.Normal) {
    val lineHeight = with(LocalDensity.current) { height.sp.toDp() }
    Text(
        text = text,
        modifier = Modifier.height(lineHeight).wrapContentHeight(unbounded = true),
        color = color,
        fontSize = size.sp,
        fontWeight = weight,
        maxLines = 1,
    )
}

private const val MAX_FONT_SCALE = 1.1f
private const val STOP_HEIGHT = 0.31f
private const val REMINDER_TEXT_HEIGHT = 0.63f

/** The bottom of the round screen, below a slight curve. The screen itself cuts off the corners. */
private val StopShape = GenericShape { size, _ ->
    val radius = size.width * 1.2f
    addOval(Rect(left = size.width / 2 - radius, top = 0f, right = size.width / 2 + radius, bottom = radius * 2))
}

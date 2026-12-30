package com.kelownamasjid.wear.ui.main

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.ui.FixedLine
import com.kelownamasjid.wear.ui.formatClock
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.isDimmed
import com.kelownamasjid.wear.ui.nameId
import com.kelownamasjid.wear.ui.theme.RingTrack
import java.time.Instant

/** The countdown to [next] inside a ring that shows the [progress]. */
@Composable
fun NextPrayer(next: PrayerMoment, progress: Float, now: Instant, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val isDimmed = isDimmed()
    // Seconds would stand still on a dimmed display
    val timeLeft = timeLeft(now, next.at, withSeconds = !isDimmed)
    val name = stringResource(next.prayer.nameId)
    val at = stringResource(
        if (next.prayer == PrayerId.JUMUAH) R.string.next_jumuah_at else R.string.next_athan_at,
        context.formatTime(next.at),
    )
    val countdownColor =
        if (isDimmed) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onBackground
    val description = stringResource(R.string.spoken_next, name, context.speak(timeLeft), at)

    BoxWithConstraints(modifier.fillMaxWidth()) {
        val density = LocalDensity.current
        // Drawn for the larger watch. Everything keeps its proportions on the smaller one, and must fit without scrolling.
        val scaled = Density(density.density * (maxWidth / 225.dp), density.fontScale.coerceAtMost(MAX_FONT_SCALE))
        CompositionLocalProvider(LocalDensity provides scaled) {
            Ring(progress, isDimmed, Modifier.fillMaxSize())
            Text(
                text = context.formatClock(now),
                modifier = Modifier.align(Alignment.TopCenter).padding(top = 5.dp),
                fontSize = 13.sp,
            )
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(bottom = 18.dp)
                    .clearAndSetSemantics { contentDescription = description },
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                FixedLine(AnnotatedString(name), MaterialTheme.colorScheme.primary, size = 24, height = 34, FontWeight.Bold)
                FixedLine(countdown(timeLeft), countdownColor, size = 47, height = 54, FontWeight.Bold)
                FixedLine(AnnotatedString(at), MaterialTheme.colorScheme.onSurfaceVariant, size = 17, height = 34)
            }
            if (!isDimmed) Chevron(Modifier.align(Alignment.BottomCenter).padding(bottom = 23.dp))
        }
    }
}

/** Takes the place of [NextPrayer] until the first download. */
@Composable
fun NoTimes(isLoading: Boolean, onRetry: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxWidth()) {
        Column(
            modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (isLoading) {
                Text(stringResource(R.string.loading_times), textAlign = TextAlign.Center)
            } else {
                Text(stringResource(R.string.no_times), textAlign = TextAlign.Center)
                Text(
                    text = stringResource(R.string.check_connection),
                    fontSize = 14.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
                Button(onRetry, colors = ButtonDefaults.filledTonalButtonColors()) { Text(stringResource(R.string.try_again)) }
            }
        }
        Chevron(Modifier.align(Alignment.BottomCenter).padding(bottom = 9.dp))
    }
}

/** The numbers large and the units small, in the order of the language. */
@Composable
private fun countdown(left: TimeLeft): AnnotatedString {
    val text = when {
        left.hours > 0 -> stringResource(R.string.countdown_hours, left.hours.toString(), left.minutes.toString())
        left.minutes > 0 -> stringResource(R.string.countdown_minutes, left.minutes.toString())
        else -> stringResource(R.string.countdown_seconds, left.seconds.toString())
    }
    return buildAnnotatedString {
        for (character in text) {
            if (character.isDigit()) append(character) else withStyle(UNIT_STYLE) { append(character) }
        }
    }
}

/** For screen readers, such as "1 hour and 24 minutes". */
private fun Context.speak(left: TimeLeft): String {
    fun count(id: Int, count: Int) = resources.getQuantityString(id, count, count.toString())
    return when {
        left.hours > 0 && left.minutes > 0 ->
            getString(R.string.spoken_and, count(R.plurals.hours, left.hours), count(R.plurals.minutes, left.minutes))
        left.hours > 0 -> count(R.plurals.hours, left.hours)
        left.minutes > 0 -> count(R.plurals.minutes, left.minutes)
        else -> count(R.plurals.seconds, left.seconds)
    }
}

/** Open at the top, where the time is. Clockwise in Arabic too, like a clock. Only a thin line while dimmed. */
@Composable
private fun Ring(progress: Float, isDimmed: Boolean, modifier: Modifier) {
    val color = MaterialTheme.colorScheme.primaryDim
    Canvas(modifier) {
        val stroke = Stroke((if (isDimmed) DIMMED_RING_WIDTH else RING_WIDTH).toPx(), cap = StrokeCap.Round)
        inset(RING_WIDTH.toPx()) {
            if (!isDimmed) drawArc(RingTrack, RING_START, RING_SWEEP, useCenter = false, style = stroke)
            drawArc(color, RING_START, RING_SWEEP * progress, useCenter = false, style = stroke)
        }
    }
}

@Composable
private fun Chevron(modifier: Modifier) {
    val color = MaterialTheme.colorScheme.onSurfaceVariant
    Canvas(modifier.size(width = 14.dp, height = 7.dp)) {
        val path = Path().apply {
            moveTo(0f, 0f)
            lineTo(center.x, size.height)
            lineTo(size.width, 0f)
        }
        drawPath(path, color, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

private const val MAX_FONT_SCALE = 1.15f
private val UNIT_STYLE = SpanStyle(fontSize = 21.sp, fontWeight = FontWeight.Medium)
private val RING_WIDTH = 6.dp
private val DIMMED_RING_WIDTH = 1.5.dp

// Degrees, clockwise from the right
private const val RING_START = -62f
private const val RING_SWEEP = 304f

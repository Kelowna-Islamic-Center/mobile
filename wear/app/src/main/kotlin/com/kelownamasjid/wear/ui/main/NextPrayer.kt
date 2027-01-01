package com.kelownamasjid.wear.ui.main

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.LocalTextStyle
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.ui.FixedLine
import com.kelownamasjid.wear.ui.formatClock
import com.kelownamasjid.wear.ui.formatHijriDay
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.isDimmed
import com.kelownamasjid.wear.ui.nameId
import com.kelownamasjid.wear.ui.theme.RingTrack
import com.kelownamasjid.wear.ui.theme.SettingValue
import com.kelownamasjid.wear.ui.theme.WarningText
import java.time.Instant

/** The countdown to [next] inside a ring that shows how much of the time to it is over, and the [lines] below it. */
@Composable
fun NextPrayer(
    state: MainState,
    next: PrayerMoment,
    now: Instant,
    lines: InfoLines,
    onPauseClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val isDimmed = isDimmed()
    // Seconds would stand still on a dimmed display
    val timeLeft = timeLeft(now, next.at, withSeconds = !isDimmed)
    val name = stringResource(next.prayer.nameId)
    val at = stringResource(
        when {
            state.isIftarNext -> R.string.iftar_at
            next.prayer == PrayerId.JUMUAH -> R.string.next_jumuah_at
            else -> R.string.next_athan_at
        },
        context.formatTime(next.at),
    )
    val countdownColor =
        if (isDimmed) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onBackground
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    // Too many lines leave no room for it. The settings show it too.
    val hijri = state.hijri?.takeIf { lines.count < 3 }?.let { context.formatHijriDay(it) }
    val description = listOfNotNull(
        stringResource(R.string.spoken_next, name, context.speak(timeLeft), at),
        lines.warning.takeIf { it.isNotEmpty() }?.joinToString(". "),
        lines.spokenIftar,
        hijri,
    ).joinToString(". ")

    BoxWithConstraints(modifier.fillMaxWidth()) {
        val density = LocalDensity.current
        // Drawn for the larger watch. Everything keeps its proportions on the smaller one, and must fit without scrolling.
        val scaled = Density(density.density * (maxWidth / 225.dp), density.fontScale.coerceAtMost(MAX_FONT_SCALE))
        CompositionLocalProvider(LocalDensity provides scaled) {
            Ring(state.progress, isDimmed, Modifier.fillMaxSize())
            Text(
                text = context.formatClock(now),
                modifier = Modifier.align(Alignment.TopCenter).padding(top = 5.dp),
                fontSize = 13.sp,
            )
            if (hijri != null) {
                // The clock is as high as its letters
                val top = 5.dp + with(scaled) { 17.sp.toDp() }
                Box(Modifier.align(Alignment.TopCenter).padding(top = top).clearAndSetSemantics {}) {
                    InfoLine(hijri, muted, size = 12, maxWidth = HIJRI_WIDTH)
                }
            }
            val isFull = lines.count > 0
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(top = if (lines.count == 2) 16.dp else 0.dp, bottom = if (isFull) 12.dp else 18.dp)
                    .clearAndSetSemantics { contentDescription = description },
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                FixedLine(AnnotatedString(name), MaterialTheme.colorScheme.primary, size = 24, height = if (isFull) 28 else 34, FontWeight.Bold)
                FixedLine(countdown(timeLeft), countdownColor, size = 47, height = if (isFull) 48 else 54, FontWeight.Bold)
                FixedLine(AnnotatedString(at), muted, size = 17, height = if (isFull) 24 else 34)
                for (line in lines.warning) InfoLine(line, WarningText)
                lines.pause?.let { InfoLine(it, if (isDimmed) muted else SettingValue) }
                lines.iftar?.let { InfoLine(it, if (isDimmed) muted else SettingValue) }
            }
            if (!isDimmed) Chevron(Modifier.align(Alignment.BottomCenter).padding(bottom = 23.dp))
            // Larger than the line, to be easy to hit
            lines.pause?.let { text ->
                Box(
                    Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .height(PAUSE_TARGET)
                        .clickable(role = Role.Button, onClick = onPauseClick)
                        .semantics { contentDescription = text },
                )
            }
        }
    }
}

/** Like [FixedLine], with smaller letters if the text would touch the ring. */
@Composable
private fun InfoLine(text: String, color: Color, size: Int = 13, maxWidth: Dp = INFO_WIDTH) {
    val lineHeight = with(LocalDensity.current) { 16.sp.toDp() }
    BasicText(
        text = text,
        modifier = Modifier.widthIn(max = maxWidth).height(lineHeight).wrapContentHeight(unbounded = true),
        style = LocalTextStyle.current.copy(color = color),
        softWrap = false,
        maxLines = 1,
        autoSize = TextAutoSize.StepBased(minFontSize = 8.sp, maxFontSize = size.sp, stepSize = 0.25.sp),
    )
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
    val text = countdownText(left)
    return buildAnnotatedString {
        for (character in text) {
            if (character.isDigit()) append(character) else withStyle(UNIT_STYLE) { append(character) }
        }
    }
}

@Composable
internal fun countdownText(left: TimeLeft): String = when {
    left.hours > 0 -> stringResource(R.string.countdown_hours, left.hours.toString(), left.minutes.toString())
    left.minutes > 0 -> stringResource(R.string.countdown_minutes, left.minutes.toString())
    else -> stringResource(R.string.countdown_seconds, left.seconds.toString())
}

/** For screen readers, such as "1 hour and 24 minutes". */
internal fun Context.speak(left: TimeLeft): String {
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
private val HIJRI_WIDTH = 112.dp
private val INFO_WIDTH = 150.dp
private val PAUSE_TARGET = 72.dp
private val RING_WIDTH = 6.dp
private val DIMMED_RING_WIDTH = 1.5.dp

// Degrees, clockwise from the right
private const val RING_START = -62f
private const val RING_SWEEP = 304f

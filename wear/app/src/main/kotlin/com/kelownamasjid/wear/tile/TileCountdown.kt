package com.kelownamasjid.wear.tile

import android.content.Context
import androidx.wear.protolayout.TypeBuilders.StringLayoutConstraint
import androidx.wear.protolayout.TypeBuilders.StringProp
import androidx.wear.protolayout.expression.DynamicBuilders.DynamicInstant
import androidx.wear.protolayout.expression.DynamicBuilders.DynamicInt32
import androidx.wear.protolayout.expression.DynamicBuilders.DynamicString
import com.kelownamasjid.wear.R
import java.time.Instant

/** "in 1h 24m", counted by the watch. */
internal fun Context.countdown(next: Instant, clock: DynamicInstant): StringProp =
    // Nothing until the watch has counted: an old time would be wrong
    StringProp.Builder("").setDynamicValue(countdownText(next, clock)).build()

/** The room it needs at most. */
internal fun Context.countdownRoom(): StringLayoutConstraint =
    StringLayoutConstraint.Builder(getString(R.string.in_time, getString(R.string.countdown_hours, "12", "59"))).build()

private fun Context.countdownText(next: Instant, clock: DynamicInstant): DynamicString {
    // Rounded up to a minute like on the main screen
    val left = clock.durationUntil(DynamicInstant.withSecondsPrecision(next.plusSeconds(59)))
    val hours = left.toIntHours()
    val minutes = left.minutesPart
    return DynamicString.onCondition(hours.gt(0))
        .use(filled(getString(R.string.in_time, getString(R.string.countdown_hours, FIRST, SECOND)), hours, minutes))
        .elseUse(filled(getString(R.string.in_time, getString(R.string.countdown_minutes, FIRST)), minutes))
}

private const val FIRST = "#0"
private const val SECOND = "#1"

/** [text] with [numbers] in the place of #0 and #1. */
private fun filled(text: String, vararg numbers: DynamicInt32): DynamicString =
    text.split("#").let { parts ->
        parts.drop(1).fold(DynamicString.constant(parts.first())) { result, part ->
            result.concat(numbers[part[0].digitToInt()].format()).concat(DynamicString.constant(part.drop(1)))
        }
    }

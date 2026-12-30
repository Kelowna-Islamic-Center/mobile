package com.kelownamasjid.wear.complication

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.res.Resources
import android.graphics.drawable.Icon
import android.text.TextUtils
import androidx.annotation.StringRes
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationText
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.CountDownTimeReference
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.NoDataComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.data.TimeDifferenceComplicationText
import androidx.wear.watchface.complications.data.TimeDifferenceStyle
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.glances.formatTimeParts
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.nameId
import java.time.Instant
import java.util.concurrent.TimeUnit

/** The texts are in the language of this context. [label] says which complication it is. */
internal fun Context.athanComplication(type: ComplicationType, @StringRes label: Int, athan: PrayerMoment): ComplicationData {
    val name = getString(athan.prayer.nameId)
    val nameAndTime = getString(R.string.prayer_and_time, name, formatTime(athan.at))
    return complication(
        type,
        // No room for AM or PM
        shortText = plain(formatTimeParts(athan.at).first),
        shortTitle = name,
        longText = plain(nameAndTime),
        label = getString(label),
        description = plain(getString(R.string.label_and_value, getString(label), nameAndTime)),
    )
}

/** The time left to [athan], and the ring filled up to [progress]. */
internal fun Context.countdownComplication(type: ComplicationType, athan: PrayerMoment, progress: Float): ComplicationData =
    countdown(type, athan, progress) { timeUntil(athan.at, it) }

/** With a fixed time, because a preview must not change. */
internal fun Context.countdownPreview(type: ComplicationType, athan: PrayerMoment): ComplicationData =
    countdown(type, athan, progress = 0.4f) { plain(TextUtils.expandTemplate(it, getString(R.string.countdown_hours, "1", "24"))) }

/** [timeLeft] writes the time into a text in the place of ^1. */
private fun Context.countdown(
    type: ComplicationType,
    athan: PrayerMoment,
    progress: Float,
    timeLeft: (String) -> ComplicationText,
): ComplicationData {
    val name = getString(athan.prayer.nameId)
    val label = getString(R.string.countdown_to_athan)
    val longText = getString(R.string.prayer_in, name, "^1")
    return complication(
        type,
        shortText = timeLeft("^1"),
        shortTitle = name,
        longText = timeLeft(longText),
        label = label,
        description = timeLeft(getString(R.string.label_and_value, label, longText)),
        icon = MonochromaticImage.Builder(Icon.createWithResource(this, R.drawable.ic_notification)).build(),
        progress = progress,
    )
}

/**
 * Counted by the watch face, in the language of the watch. Hours and minutes in words are only short enough in English.
 * In other languages Android would leave out the minutes, so there it is "in 2:10".
 */
private fun Context.timeUntil(at: Instant, text: String): ComplicationText {
    val isEnglish = Resources.getSystem().configuration.locales[0].language == "en"
    val style = if (isEnglish) TimeDifferenceStyle.SHORT_DUAL_UNIT else TimeDifferenceStyle.STOPWATCH
    // "2:10" alone would look like the time of the athan
    val withIn = if (!isEnglish && text == "^1") getString(R.string.in_time, text) else text
    return TimeDifferenceComplicationText.Builder(style, CountDownTimeReference(at))
        .setText(withIn)
        .setMinimumTimeUnit(TimeUnit.MINUTES)
        .setDisplayAsNow(false)
        .build()
}

/** Without times. */
internal fun Context.placeholderComplication(type: ComplicationType, @StringRes label: Int): ComplicationData =
    complication(
        type,
        shortText = plain("--:--"),
        shortTitle = getString(R.string.athan),
        longText = plain(getString(R.string.open_app_short)),
        label = getString(label),
        description = plain(getString(R.string.label_and_value, getString(label), getString(R.string.open_app))),
    )

private fun Context.complication(
    type: ComplicationType,
    shortText: ComplicationText,
    shortTitle: String,
    longText: ComplicationText,
    label: String,
    description: ComplicationText,
    icon: MonochromaticImage? = null,
    progress: Float = 0f,
): ComplicationData {
    val openApp =
        PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
    return when (type) {
        ComplicationType.SHORT_TEXT ->
            ShortTextComplicationData.Builder(shortText, description)
                .setTitle(plain(shortTitle)).setMonochromaticImage(icon).setTapAction(openApp).build()
        ComplicationType.LONG_TEXT ->
            LongTextComplicationData.Builder(longText, description)
                .setTitle(plain(label)).setMonochromaticImage(icon).setTapAction(openApp).build()
        ComplicationType.RANGED_VALUE ->
            RangedValueComplicationData.Builder(100 * progress, min = 0f, max = 100f, description)
                .setText(shortText).setTitle(plain(shortTitle)).setMonochromaticImage(icon).setTapAction(openApp).build()
        // Not in the manifest, so watch faces don't ask for it
        else -> NoDataComplicationData()
    }
}

private fun plain(text: CharSequence) = PlainComplicationText.Builder(text).build()

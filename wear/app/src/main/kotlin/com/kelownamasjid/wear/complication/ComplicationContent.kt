package com.kelownamasjid.wear.complication

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.annotation.StringRes
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.NoDataComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.glances.formatTimeParts
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.nameId

/** The texts are in the language of this context. [label] says which of the two complications it is. */
internal fun Context.athanComplication(type: ComplicationType, @StringRes label: Int, athan: PrayerMoment): ComplicationData {
    val name = getString(athan.prayer.nameId)
    val nameAndTime = getString(R.string.prayer_and_time, name, formatTime(athan.at))
    return complication(
        type,
        // No room for AM or PM
        shortText = formatTimeParts(athan.at).first,
        shortTitle = name,
        longText = nameAndTime,
        label = getString(label),
        description = nameAndTime,
    )
}

/** Without times. */
internal fun Context.placeholderComplication(type: ComplicationType, @StringRes label: Int): ComplicationData =
    complication(
        type,
        shortText = "--:--",
        shortTitle = getString(R.string.athan),
        longText = getString(R.string.open_app_short),
        label = getString(label),
        description = getString(R.string.open_app),
    )

private fun Context.complication(
    type: ComplicationType,
    shortText: String,
    shortTitle: String,
    longText: String,
    label: String,
    description: String,
): ComplicationData {
    val spoken = plain(getString(R.string.label_and_value, label, description))
    val openApp =
        PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
    return when (type) {
        ComplicationType.SHORT_TEXT ->
            ShortTextComplicationData.Builder(plain(shortText), spoken).setTitle(plain(shortTitle)).setTapAction(openApp).build()
        ComplicationType.LONG_TEXT ->
            LongTextComplicationData.Builder(plain(longText), spoken).setTitle(plain(label)).setTapAction(openApp).build()
        // Not in the manifest, so watch faces don't ask for it
        else -> NoDataComplicationData()
    }
}

private fun plain(text: String) = PlainComplicationText.Builder(text).build()

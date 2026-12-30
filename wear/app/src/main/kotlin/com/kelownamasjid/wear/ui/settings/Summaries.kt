package com.kelownamasjid.wear.ui.settings

import android.content.Context
import androidx.annotation.StringRes
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.Settings

/** Such as "On for 5 prayers". */
fun Context.athanSummary(settings: Settings): String {
    val count = settings.athans.size
    return if (count == 0) getString(R.string.off) else resources.getQuantityString(R.plurals.athan_on, count, count.toString())
}

/** Such as "10 minutes before, 2 prayers". */
fun Context.reminderSummary(settings: Settings): String {
    val count = settings.reminders.size
    if (count == 0) return getString(R.string.off)
    val prayers = resources.getQuantityString(R.plurals.prayers, count, count.toString())
    return getString(R.string.reminder_on, formatMinutes(settings.minutesBefore), prayers)
}

fun Context.formatMinutes(minutes: Int): String =
    resources.getQuantityString(R.plurals.minutes, minutes, minutes.toString())

@get:StringRes
val AlertType.nameId: Int
    get() = when (this) {
        AlertType.VIBRATE -> R.string.vibrate
        AlertType.SOUND -> R.string.sound
    }

@get:StringRes
val CalculationMethod.nameId: Int
    get() = when (this) {
        CalculationMethod.HANAFI -> R.string.hanafi
        CalculationMethod.HANBALI -> R.string.hanbali
    }

/** Each language in its own words, so that everyone finds the way back. */
@get:StringRes
val Language.nameId: Int
    get() = when (this) {
        Language.SYSTEM -> R.string.language_of_watch
        Language.ENGLISH -> R.string.language_english
        Language.ARABIC -> R.string.language_arabic
    }

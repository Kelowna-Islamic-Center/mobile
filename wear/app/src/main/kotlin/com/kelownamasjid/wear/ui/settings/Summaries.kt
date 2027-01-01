package com.kelownamasjid.wear.ui.settings

import android.content.Context
import androidx.annotation.StringRes
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.IftarCountdown
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.PauseLength
import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.time.PrayerId

/** Such as "On for 5 prayers". */
fun Context.athanSummary(settings: Settings): String = countSummary(settings.athans.size)

fun Context.reminderSummary(settings: Settings): String = countSummary(settings.reminders.size)

private fun Context.countSummary(count: Int): String =
    if (count == 0) getString(R.string.off) else resources.getQuantityString(R.plurals.on_for_prayers, count, count.toString())

/** Such as "10 minutes before" or "Off". */
fun Context.reminderSummary(settings: Settings, prayer: PrayerId): String =
    if (prayer in settings.reminders) getString(R.string.time_before, formatMinutes(settings.minutesBefore(prayer))) else getString(R.string.off)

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

@get:StringRes
val PauseLength.nameId: Int
    get() = when (this) {
        PauseLength.HOUR -> R.string.pause_hour
        PauseLength.UNTIL_TOMORROW -> R.string.pause_until_tomorrow
        PauseLength.THREE_DAYS -> R.string.pause_three_days
        PauseLength.WEEK -> R.string.pause_week
    }

@get:StringRes
val IftarCountdown.nameId: Int
    get() = when (this) {
        IftarCountdown.OFF -> R.string.off
        IftarCountdown.RAMADAN -> R.string.iftar_ramadan
        IftarCountdown.ALWAYS -> R.string.iftar_always
    }

/** Each language in its own words, so that everyone finds the way back. */
@get:StringRes
val Language.nameId: Int
    get() = when (this) {
        Language.SYSTEM -> R.string.language_of_watch
        Language.ENGLISH -> R.string.language_english
        Language.ARABIC -> R.string.language_arabic
    }

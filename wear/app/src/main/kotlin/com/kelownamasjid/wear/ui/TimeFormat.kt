package com.kelownamasjid.wear.ui

import android.content.Context
import android.text.format.DateFormat
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.time.KelownaTime
import java.time.Instant

/**
 * The time in Kelowna in the language of this context, such as "3:19 PM", "3:19 م" or "15:19".
 * With 12 or 24 hours as set on the watch, and always with Western digits.
 */
fun Context.formatTime(instant: Instant): String {
    val time = KelownaTime.toLocal(instant)
    // Without the setting Android decides by the language, and that must be the watch's, not the app's
    val is24Hours = DateFormat.is24HourFormat(applicationContext)
    // Not a formatter for the language, it could use Arabic digits
    val minute = time.minute.toString().padStart(2, '0')
    if (is24Hours) return "${time.hour}:$minute"
    val hour = (time.hour + 11) % 12 + 1
    return getString(if (time.hour < 12) R.string.time_am else R.string.time_pm, "$hour:$minute")
}

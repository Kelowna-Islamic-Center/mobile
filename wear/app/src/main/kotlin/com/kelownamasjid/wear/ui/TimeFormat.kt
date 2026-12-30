package com.kelownamasjid.wear.ui

import android.content.Context
import android.text.format.DateFormat
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.time.HijriDate
import com.kelownamasjid.wear.time.KelownaTime
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.TextStyle
import java.util.Locale

/**
 * The time in Kelowna in the language of this context, such as "3:19 PM", "3:19 م" or "15:19".
 * With 12 or 24 hours as set on the watch, and always with Western digits.
 */
fun Context.formatTime(instant: Instant): String {
    val time = KelownaTime.toLocal(instant).toLocalTime()
    val digits = formatDigits(time)
    if (is24Hours()) return digits
    return getString(if (time.hour < 12) R.string.time_am else R.string.time_pm, digits)
}

/** What the watch's own clock shows, in the watch's time zone and without AM or PM. */
fun Context.formatClock(now: Instant): String = formatDigits(now.atZone(ZoneId.systemDefault()).toLocalTime())

/** Whether the watch's own clock shows the same as one in Kelowna. */
fun isWatchOnKelownaTime(now: Instant): Boolean =
    now.atZone(ZoneId.systemDefault()).toLocalDateTime() == KelownaTime.toLocal(now)

/** Such as "Wed 30 Dec". */
fun Context.formatWeekdayAndDate(date: LocalDate): String =
    getString(R.string.weekday_and_date, date.dayOfWeek.getDisplayName(TextStyle.SHORT, locale), formatDate(date))

/** Such as "30 Dec". */
fun Context.formatDate(date: LocalDate): String =
    getString(R.string.day_and_month, date.dayOfMonth.toString(), date.month.getDisplayName(TextStyle.SHORT, locale))

/** The end of a pause: the time, and the date too if it isn't within a day. */
fun Context.formatPauseEnd(end: Instant, now: Instant): String =
    if (end <= now + Duration.ofDays(1)) formatTime(end) else formatDateAndTime(end)

/** The same for one line of the main screen, where a date and a time don't fit. */
fun Context.formatPauseEndBriefly(end: Instant, now: Instant): String =
    if (end <= now + Duration.ofDays(1)) formatTime(end) else formatDate(KelownaTime.date(end))

/** Such as "30 Dec, 3:19 PM". A line never breaks before PM. */
fun Context.formatDateAndTime(at: Instant): String =
    getString(R.string.date_and_time, formatDate(KelownaTime.date(at)), formatTime(at).replace(' ', '\u00A0'))

/** Such as "21 Rajab 1448". */
fun Context.formatHijriDate(date: HijriDate): String =
    getString(R.string.hijri_day_and_year, formatHijriDay(date), date.year.toString())

/** Such as "21 Rajab". */
fun Context.formatHijriDay(date: HijriDate): String =
    getString(R.string.day_and_month, date.day.toString(), resources.getStringArray(R.array.hijri_months)[date.month - 1])

private val Context.locale: Locale get() = resources.configuration.locales[0]

private fun Context.is24Hours(): Boolean =
    // Without the setting Android decides by the language, and that must be the watch's, not the app's
    DateFormat.is24HourFormat(applicationContext)

private fun Context.formatDigits(time: LocalTime): String {
    // Not a formatter for the language, it could use Arabic digits
    val minute = time.minute.toString().padStart(2, '0')
    val hour = if (is24Hours()) time.hour else (time.hour + 11) % 12 + 1
    return "$hour:$minute"
}

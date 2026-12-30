package com.kelownamasjid.wear.time

import java.time.Instant
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** A date of the Umm al-Qura calendar. [month] is from 1 to 12. */
data class HijriDate(val year: Int, val month: Int, val day: Int)

const val RAMADAN = 9

private const val FIRST_YEAR = 1447
private val FIRST_DAY = LocalDate.of(2025, 6, 26)

// The months with 30 days, one number for each year and one bit for each month, the lowest for the first. The others
// have 29. From the table of the mobile app (package hijri), because Java's calendar is a day off for some months
// from 1451 on.
private val LONG_MONTHS = (
    "55d ada 6d4 6a5 54b a97 54e aae 5ac ba9 d92 b25 64b cab 55a b55 6d2 ea5 " +
        "e4a a95 52d aad 36c 759 6d2 695 52d a5b 4ba 9ba 3b4 b69 b52 aa6 4b6 96d " +
        "2ec 6d9 db2 d54 d2a a56 4ae 96d d6a b54 b29 a93 52b a57 536 ab5 6aa e93"
    ).split(" ").map { it.toInt(16) }

/** The Hijri date in the daytime of [date], null outside of the years 1447 to 1500. */
fun hijriDate(date: LocalDate): HijriDate? {
    var day = ChronoUnit.DAYS.between(FIRST_DAY, date).toInt()
    if (day < 0) return null
    LONG_MONTHS.forEachIndexed { index, longMonths ->
        for (month in 1..12) {
            val length = 29 + (longMonths shr (month - 1) and 1)
            if (day < length) return HijriDate(FIRST_YEAR + index, month, day + 1)
            day -= length
        }
    }
    return null
}

/** The Hijri date at [now], moved by [correction] days. A new one begins at Maghrib. */
fun Timetable.hijriDate(now: Instant, correction: Int): HijriDate? {
    val today = KelownaTime.date(now)
    val maghrib = listFor(today).find { it.prayer == PrayerId.MAGHRIB }
    val isAfterMaghrib = maghrib != null && now >= maghrib.at
    return hijriDate(today.plusDays(correction + if (isAfterMaghrib) 1L else 0L))
}

package com.kelownamasjid.wear.time

import java.time.LocalTime

// \p{Z} because times can contain a no-break space, [0-9] because \d also matches Arabic digits on Android
private val TIME_PATTERN = Regex(
    """([0-9]{1,2}):([0-9]{2})(?::[0-9]{2})?[\s\p{Z}]*(?:([ap])\.?[\s\p{Z}]*m\.?)?""",
    RegexOption.IGNORE_CASE,
)

/** Reads times such as "7:05 AM" or "19:05", null for anything else such as "No Internet". */
fun parsePrayerTime(text: String): LocalTime? {
    val (hourText, minuteText, period) = TIME_PATTERN.matchEntire(text.trim())?.destructured ?: return null
    val hour = hourText.toInt()
    val minute = minuteText.toInt()
    if (minute > 59) return null

    return when {
        period.isEmpty() -> if (hour <= 23) LocalTime.of(hour, minute) else null
        hour !in 1..12 -> null
        else -> LocalTime.of(hour % 12 + if (period.equals("p", ignoreCase = true)) 12 else 0, minute)
    }
}

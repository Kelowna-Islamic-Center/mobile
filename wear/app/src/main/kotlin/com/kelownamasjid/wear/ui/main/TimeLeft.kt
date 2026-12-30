package com.kelownamasjid.wear.ui.main

import java.time.Duration
import java.time.Instant

private const val SECOND = 1_000L
private const val MINUTE = 60 * SECOND

/** [seconds] only in the last minute, else 0. */
data class TimeLeft(val hours: Int, val minutes: Int, val seconds: Int)

/** Rounded up, so that the countdown ends exactly at [next]. Without [withSeconds] the last minute is a whole one. */
fun timeLeft(now: Instant, next: Instant, withSeconds: Boolean = true): TimeLeft {
    val seconds = ((Duration.between(now, next).toMillis() + SECOND - 1) / SECOND).toInt()
    if (seconds < 60 && withSeconds) return TimeLeft(0, 0, seconds)
    val minutes = (seconds + 59) / 60
    return TimeLeft(minutes / 60, minutes % 60, 0)
}

/** The milliseconds until the screen must change: every minute, and every second in the minute before [next]. */
fun millisUntilChange(now: Instant, next: Instant?, withSeconds: Boolean = true): Long {
    val isLastMinute = withSeconds && next != null && Duration.between(now, next).toMillis() <= MINUTE
    // Prayers are at whole minutes, so the countdown changes together with the clock
    val step = if (isLastMinute) SECOND else MINUTE
    return step - now.toEpochMilli() % step
}

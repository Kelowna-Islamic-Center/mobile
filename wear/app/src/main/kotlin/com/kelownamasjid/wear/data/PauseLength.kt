package com.kelownamasjid.wear.data

import com.kelownamasjid.wear.time.KelownaTime
import java.time.Duration
import java.time.Instant
import java.time.LocalTime
import java.time.temporal.ChronoUnit

enum class PauseLength {
    HOUR, UNTIL_TOMORROW, THREE_DAYS, WEEK;

    fun startingAt(now: Instant) = Pause(from = now, until = end(now))

    /** At a whole minute, so that the alerts come back exactly at the time that the screen shows. */
    private fun end(now: Instant): Instant {
        val start = now.truncatedTo(ChronoUnit.MINUTES)
        return when (this) {
            HOUR -> start + Duration.ofHours(1)
            UNTIL_TOMORROW -> KelownaTime.toInstant(KelownaTime.date(now).plusDays(1), LocalTime.MIDNIGHT)
            THREE_DAYS -> start + Duration.ofDays(3)
            WEEK -> start + Duration.ofDays(7)
        }
    }
}

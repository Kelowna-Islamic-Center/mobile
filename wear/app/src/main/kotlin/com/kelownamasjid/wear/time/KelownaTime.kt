package com.kelownamasjid.wear.time

import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset

/**
 * Kelowna stays on UTC-7 since March 2026. The zone data of most watches is older and still changes
 * to UTC-8 in winter, so it is only used for the time before.
 */
object KelownaTime {
    private val PERMANENT_OFFSET = ZoneOffset.ofHours(-7)
    private val PERMANENT_SINCE = Instant.parse("2026-03-08T10:00:00Z")
    private val VANCOUVER = ZoneId.of("America/Vancouver")

    fun toInstant(date: LocalDate, time: LocalTime): Instant = toInstant(date, time, VANCOUVER)

    fun toLocal(instant: Instant): LocalDateTime = toLocal(instant, VANCOUVER)

    fun date(instant: Instant): LocalDate = toLocal(instant).toLocalDate()

    // The zone is a parameter so that tests can use one that doesn't know the change
    internal fun toInstant(date: LocalDate, time: LocalTime, zoneBefore: ZoneId): Instant {
        val local = date.atTime(time)
        val permanent = local.toInstant(PERMANENT_OFFSET)
        return if (permanent < PERMANENT_SINCE) local.atZone(zoneBefore).toInstant() else permanent
    }

    internal fun toLocal(instant: Instant, zoneBefore: ZoneId): LocalDateTime =
        LocalDateTime.ofInstant(instant, if (instant < PERMANENT_SINCE) zoneBefore else PERMANENT_OFFSET)
}

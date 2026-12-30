package com.kelownamasjid.wear.data

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

// The server doesn't know yet that Kelowna stays on UTC-7. It still changes to UTC-8 in winter, like Los Angeles.
// Not America/Vancouver, because a watch with new zone data has the correct rules for that.
private val SERVER_ZONE = ZoneId.of("America/Los_Angeles")

/** The date that the server means by "today". In winter it is still yesterday until 1 AM in Kelowna. */
internal fun serverDate(instant: Instant): LocalDate = instant.atZone(SERVER_ZONE).toLocalDate()

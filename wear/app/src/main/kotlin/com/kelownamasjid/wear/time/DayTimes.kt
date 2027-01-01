package com.kelownamasjid.wear.time

import java.time.LocalDate
import java.time.LocalTime

data class DayTimes(val date: LocalDate, val times: Map<PrayerId, LocalTime>)

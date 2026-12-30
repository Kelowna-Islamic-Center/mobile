package com.kelownamasjid.wear.data

import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId

enum class AlertType { VIBRATE, SOUND }

enum class CalculationMethod { HANAFI, HANBALI }

enum class Language { SYSTEM, ENGLISH, ARABIC }

val MINUTES_BEFORE_CHOICES = listOf(5, 10, 15, 20, 30)

/** [athans] and [reminders] are the prayers for which they are on, out of [ATHAN_PRAYERS]. */
data class Settings(
    val athans: Set<PrayerId> = ATHAN_PRAYERS.toSet(),
    val reminders: Set<PrayerId> = emptySet(),
    val minutesBefore: Int = 10,
    val alertType: AlertType = AlertType.VIBRATE,
    val calculationMethod: CalculationMethod = CalculationMethod.HANAFI,
    val language: Language = Language.SYSTEM,
)

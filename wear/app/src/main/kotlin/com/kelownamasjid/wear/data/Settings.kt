package com.kelownamasjid.wear.data

import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.REMINDER_PRAYERS
import java.time.Duration
import java.time.Instant

enum class AlertType { VIBRATE, SOUND }

enum class CalculationMethod { HANAFI, HANBALI }

enum class IftarCountdown { OFF, RAMADAN, ALWAYS }

enum class Language { SYSTEM, ENGLISH, ARABIC }

val MINUTES_BEFORE_CHOICES = listOf(5, 10, 15, 20, 30, 45, 60)
const val DEFAULT_MINUTES_BEFORE = 10

val HIJRI_CORRECTIONS = listOf(-1, 0, 1)

/** How far the watch may set back its clock during a pause. */
private val CLOCK_CORRECTION = Duration.ofMinutes(10)

/** [from] is when it was chosen. The alerts whose time is before [until] are left out. */
data class Pause(val from: Instant, val until: Instant)

/**
 * [athans] and [reminders] are the prayers for which they are on, out of [ATHAN_PRAYERS] and [REMINDER_PRAYERS].
 * [reminderMinutes] has all [REMINDER_PRAYERS], also those that are off.
 */
data class Settings(
    val athans: Set<PrayerId> = ATHAN_PRAYERS.toSet(),
    val reminders: Set<PrayerId> = emptySet(),
    val reminderMinutes: Map<PrayerId, Int> = REMINDER_PRAYERS.associateWith { DEFAULT_MINUTES_BEFORE },
    val pause: Pause? = null,
    val alertType: AlertType = AlertType.VIBRATE,
    val calculationMethod: CalculationMethod = CalculationMethod.HANAFI,
    val iftarCountdown: IftarCountdown = IftarCountdown.RAMADAN,
    val hijriCorrection: Int = 0,
    val language: Language = Language.SYSTEM,
) {
    /** The minutes before [prayer] also if its reminder is off. */
    fun minutesBefore(prayer: PrayerId): Int = reminderMinutes[prayer] ?: DEFAULT_MINUTES_BEFORE

    /** Turns the reminder for [prayer] off if [minutes] is null. */
    fun withReminder(prayer: PrayerId, minutes: Int?): Settings =
        if (minutes == null) {
            copy(reminders = reminders - prayer)
        } else {
            copy(reminders = reminders + prayer, reminderMinutes = reminderMinutes + (prayer to minutes))
        }

    /**
     * When the alerts come back, null if they aren't paused at [now]. A pause doesn't count before its start: that one
     * was chosen while the watch's clock was ahead, and must not keep the alerts silent for days.
     */
    fun pauseEnd(now: Instant): Instant? = pause?.takeIf { now >= it.from - CLOCK_CORRECTION && now < it.until }?.until
}

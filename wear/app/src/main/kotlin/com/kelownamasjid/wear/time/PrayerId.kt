package com.kelownamasjid.wear.time

enum class PrayerId(val apiId: String) {
    FAJR("fajr"),
    SHUROOQ("shurooq"),
    DUHR("duhr"),
    ASR("asr"),
    MAGHRIB("maghrib"),
    ISHA("isha"),
    JUMUAH("jumuah");

    companion object {
        fun fromApiId(id: String): PrayerId? = entries.find { it.apiId.equals(id, ignoreCase = true) }
    }
}

/** Shurooq has no athan. On Fridays the Duhr athan stands for Jumuah. */
val ATHAN_PRAYERS = listOf(PrayerId.FAJR, PrayerId.DUHR, PrayerId.ASR, PrayerId.MAGHRIB, PrayerId.ISHA)

/** On Fridays the reminder for Jumuah replaces the one for Duhr. */
val REMINDER_PRAYERS = ATHAN_PRAYERS + PrayerId.JUMUAH

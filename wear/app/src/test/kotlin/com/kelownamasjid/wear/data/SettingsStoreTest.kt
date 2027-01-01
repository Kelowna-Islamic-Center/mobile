package com.kelownamasjid.wear.data

import android.app.Application
import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.REMINDER_PRAYERS
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class SettingsStoreTest {
    private val context: Application = RuntimeEnvironment.getApplication()
    private var changes = 0

    private fun store() = SettingsStore(context) { changes++ }

    @Test
    fun `starts with every athan on, no reminders, and vibration`() {
        assertEquals(
            Settings(
                athans = setOf(PrayerId.FAJR, PrayerId.DUHR, PrayerId.ASR, PrayerId.MAGHRIB, PrayerId.ISHA),
                reminders = emptySet(),
                reminderMinutes = (ATHAN_PRAYERS + PrayerId.JUMUAH).associateWith { 10 },
                pause = null,
                alertType = AlertType.VIBRATE,
                calculationMethod = CalculationMethod.HANAFI,
                iftarCountdown = IftarCountdown.RAMADAN,
                hijriCorrection = 0,
                language = Language.SYSTEM,
            ),
            store().current,
        )
    }

    @Test
    fun `changes survive a restart`() {
        val changed = Settings(
            athans = emptySet(),
            reminders = setOf(PrayerId.FAJR, PrayerId.ISHA),
            reminderMinutes = REMINDER_PRAYERS.zip(listOf(5, 15, 20, 30, 45, 60)).toMap(),
            pause = Pause(Instant.parse("2026-12-30T21:55:42Z"), Instant.parse("2026-12-30T22:55:00Z")),
            alertType = AlertType.SOUND,
            calculationMethod = CalculationMethod.HANBALI,
            iftarCountdown = IftarCountdown.ALWAYS,
            hijriCorrection = -1,
            language = Language.ARABIC,
        )
        val store = store()
        store.update { changed }
        assertEquals(changed, store.flow.value)
        assertEquals(changed, store().current)
        store.update { it.copy(pause = null) }
        assertEquals(changed.copy(pause = null), store().current)
    }

    @Test
    fun `reports real changes only`() {
        val store = store()
        store.update { it.withReminder(PrayerId.ASR, 15) }
        store.update { it.withReminder(PrayerId.ASR, 15) }
        assertEquals(1, changes)
    }

    @Test
    fun `unknown saved values become the default`() {
        val preferences = context.deviceProtectedPreferences("settings")
        preferences.edit()
            .putStringSet("athans", setOf("FAJR", "SHUROOQ", "WITR"))
            .putString("reminders", "FAJR")
            .putInt("minutesBefore", 7)
            .putString("alertType", "SMELL")
            .putInt("calculationMethod", 1)
            .putInt("minutesBefore.ASR", 0)
            .putString("pausedUntil", "tomorrow")
            .putString("iftarCountdown", "NEVER")
            .putInt("hijriCorrection", 2)
            .putString("language", "")
            .commit()
        assertEquals(Settings(athans = setOf(PrayerId.FAJR)), store().current)
    }

    @Test
    fun `a pause without its start doesn't count`() {
        val preferences = context.deviceProtectedPreferences("settings")
        preferences.edit().putLong("pausedUntil", Instant.parse("2026-12-30T22:55:00Z").toEpochMilli()).commit()
        assertEquals(null, store().current.pause)
    }

    private fun saveAsVersion1(reminders: Set<String>, minutes: Int) = context.deviceProtectedPreferences("settings").edit()
        .putStringSet("athans", setOf("FAJR"))
        .putStringSet("reminders", reminders)
        .putInt("minutesBefore", minutes)
        .putString("alertType", "SOUND")
        .putString("calculationMethod", "HANBALI")
        .putString("language", "ARABIC")
        .commit()

    @Test
    fun `the one reminder time of version 1 goes to all prayers, and Jumuah is on like Duhr`() {
        saveAsVersion1(setOf("DUHR", "ISHA"), 20)
        val kept = Settings(
            athans = setOf(PrayerId.FAJR),
            reminders = setOf(PrayerId.DUHR, PrayerId.ISHA, PrayerId.JUMUAH),
            reminderMinutes = REMINDER_PRAYERS.associateWith { 20 },
            alertType = AlertType.SOUND,
            calculationMethod = CalculationMethod.HANBALI,
            language = Language.ARABIC,
        )
        assertEquals(kept, store().current)
        assertEquals("nothing was saved yet", kept, store().current)

        saveAsVersion1(setOf("ISHA"), 20)
        assertEquals(setOf(PrayerId.ISHA), store().current.reminders)
    }

    @Test
    fun `after the first change Jumuah no longer follows Duhr`() {
        saveAsVersion1(setOf("DUHR"), 20)
        store().update { it.withReminder(PrayerId.JUMUAH, null).withReminder(PrayerId.FAJR, 60) }
        val settings = store().current
        assertEquals(setOf(PrayerId.DUHR, PrayerId.FAJR), settings.reminders)
        assertEquals(60, settings.minutesBefore(PrayerId.FAJR))
        assertEquals(20, settings.minutesBefore(PrayerId.JUMUAH))
        assertEquals(20, settings.minutesBefore(PrayerId.DUHR))
    }
}

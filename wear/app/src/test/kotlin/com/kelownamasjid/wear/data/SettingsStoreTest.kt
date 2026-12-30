package com.kelownamasjid.wear.data

import android.app.Application
import com.kelownamasjid.wear.time.PrayerId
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
                minutesBefore = 10,
                alertType = AlertType.VIBRATE,
                calculationMethod = CalculationMethod.HANAFI,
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
            minutesBefore = 30,
            alertType = AlertType.SOUND,
            calculationMethod = CalculationMethod.HANBALI,
            language = Language.ARABIC,
        )
        val store = store()
        store.update { changed }
        assertEquals(changed, store.flow.value)
        assertEquals(changed, store().current)
    }

    @Test
    fun `reports real changes only`() {
        val store = store()
        store.update { it.copy(minutesBefore = 15) }
        store.update { it.copy(minutesBefore = 15) }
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
            .putString("language", "")
            .commit()
        assertEquals(Settings(athans = setOf(PrayerId.FAJR)), store().current)
    }
}

package com.kelownamasjid.wear.alerts

import android.app.Application
import com.kelownamasjid.wear.data.deviceProtectedPreferences
import com.kelownamasjid.wear.time.PrayerId
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class AlertLogTest {
    private val context: Application = RuntimeEnvironment.getApplication()
    private val alert = Alert(AlertKind.REMINDER, PrayerId.ASR, at("15:19"), at("15:09"), isTest = true)

    @Test
    fun `keeps the last 20 alerts over a restart, the newest first`() {
        val log = AlertLog(context)
        for (i in 1L..21) log.add(alert, AlertResult.VIBRATED, at("15:09").plusSeconds(i))
        log.addMissed(alert)

        val entries = AlertLog(context).entries.value
        assertEquals(log.entries.value, entries)
        assertEquals(20, entries.size)
        assertEquals(LoggedAlert(alert, AlertResult.MISSED, startedAt = null), entries[0])
        assertNull(entries[0].delay)
        assertEquals(Duration.ofSeconds(21), entries[1].delay)
        assertEquals(Duration.ofSeconds(3), entries.last().delay)
    }

    @Test
    fun `an alert that came a moment early was on time`() {
        fun delay(startedAt: String) = LoggedAlert(alert, AlertResult.VIBRATED, at(startedAt)).delay
        assertEquals(Duration.ZERO, delay("15:08:59.991"))
        assertEquals(Duration.ZERO, delay("15:08:58"))
        assertEquals("the clock was set back", Duration.ofSeconds(-3), delay("15:08:57"))
        assertEquals(Duration.ofMillis(9), delay("15:09:00.009"))
    }

    @Test
    fun `unreadable data is the same as none`() {
        for (text in listOf("", "{", "[null, 1, {}]")) {
            context.deviceProtectedPreferences("alert_log").edit().putString("entries", text).commit()
            assertTrue(AlertLog(context).entries.value.isEmpty())
            context.deviceProtectedPreferences("alert_plan").edit().putString("plan", text).commit()
            assertEquals(SavedPlan(), AlertPlanStore(context).load())
        }
    }
}

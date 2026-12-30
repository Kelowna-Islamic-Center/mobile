package com.kelownamasjid.wear.ui.alert

import com.kelownamasjid.wear.alerts.Alert
import com.kelownamasjid.wear.alerts.AlertKind
import com.kelownamasjid.wear.alerts.RunningAlert
import com.kelownamasjid.wear.alerts.at
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.roundScreenshots
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class AlertScreenTest {
    @Test
    fun athan() = roundScreenshots("alert-athan") {
        AlertScreen(RunningAlert(Alert(AlertKind.ATHAN, PrayerId.ASR, at("15:19")), minutesLeft = 1), onStop = {})
    }

    @Test
    fun reminder() = roundScreenshots("alert-reminder") {
        AlertScreen(RunningAlert(Alert(AlertKind.REMINDER, PrayerId.ASR, at("15:19"), at("15:09")), minutesLeft = 10), onStop = {})
    }

    @Test
    fun jumuah() = roundScreenshots("alert-jumuah") {
        val at = at("2027-01-01T13:30")
        AlertScreen(RunningAlert(Alert(AlertKind.REMINDER, PrayerId.JUMUAH, at, at.minusSeconds(3600)), minutesLeft = 60), onStop = {})
    }

    /** The longest name, with the largest letters that the watch offers. */
    @Test
    fun largeLetters() = roundScreenshots("alert-large-letters", fontScale = 1.24f) {
        AlertScreen(RunningAlert(Alert(AlertKind.ATHAN, PrayerId.MAGHRIB, at("17:05")), minutesLeft = 1), onStop = {})
    }
}

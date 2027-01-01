package com.kelownamasjid.wear.ui.alert

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import com.kelownamasjid.wear.alerts.AlertService
import com.kelownamasjid.wear.ui.InAppLanguage
import com.kelownamasjid.wear.ui.theme.PrayerTimesTheme
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/** Opens over everything else when an alert starts, also on a locked watch, if the watch supports or allows it. */
class AlertActivity : ComponentActivity() {
    private var hasEnded = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        lifecycleScope.launch {
            AlertService.running.first { it == null }
            hasEnded = true
            finish()
        }
        setContent {
            val running by AlertService.running.collectAsStateWithLifecycle()
            InAppLanguage {
                PrayerTimesTheme {
                    running?.let { AlertScreen(it, onStop = AlertService::stop) }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        AlertService.screenOpened(this)
    }

    override fun onPause() {
        AlertService.screenClosed(this)
        // Closed with back or a swipe. After its own end a newer alert may run already.
        if (isFinishing && !hasEnded) AlertService.stop()
        super.onPause()
    }
}

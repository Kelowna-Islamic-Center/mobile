package com.kelownamasjid.wear.ui

import android.Manifest
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import com.kelownamasjid.wear.alerts.AlertService
import com.kelownamasjid.wear.alerts.alerts
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.ui.alert.AlertScreen
import com.kelownamasjid.wear.ui.theme.PrayerTimesTheme
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    // Android asks only if it isn't allowed yet, and no longer after two refusals
    private val askForNotifications = registerForActivityResult(ActivityResultContracts.RequestPermission()) {}

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Every time, because opening the app must bring back alarms that Android has dropped
        alerts.replan()
        if (savedInstanceState == null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            askForNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) { appData.prayerTimes.updateIfNeeded() }
        }
        setContent {
            val running by AlertService.running.collectAsStateWithLifecycle()
            // Asks the watch not to show notifications over the Stop button, as the manifest does for AlertActivity
            LaunchedEffect(running != null) { setImmersive(running != null) }
            // Keeps the open page and its place while an alert shows instead
            val savedPages = rememberSaveableStateHolder()
            InAppLanguage {
                PrayerTimesTheme {
                    // The alert screen may not open by itself, least of all while the app is in use
                    running?.let {
                        BackHandler(onBack = AlertService::stop)
                        AlertScreen(it, onStop = AlertService::stop)
                    } ?: savedPages.SaveableStateProvider("pages") { AppPages() }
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
        // Swiped away while it showed an alert. Not in onDestroy, that can come much later, during the next alert.
        if (isFinishing) AlertService.stop()
        super.onPause()
    }
}

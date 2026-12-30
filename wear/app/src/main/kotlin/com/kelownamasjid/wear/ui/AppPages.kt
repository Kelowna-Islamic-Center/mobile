package com.kelownamasjid.wear.ui

import androidx.compose.runtime.Composable
import androidx.wear.compose.navigation.SwipeDismissableNavHost
import androidx.wear.compose.navigation.composable
import androidx.wear.compose.navigation.rememberSwipeDismissableNavController
import com.kelownamasjid.wear.ui.main.MainScreen
import com.kelownamasjid.wear.ui.settings.AlertTypePage
import com.kelownamasjid.wear.ui.settings.AthanPage
import com.kelownamasjid.wear.ui.settings.CalculationPage
import com.kelownamasjid.wear.ui.settings.LanguagePage
import com.kelownamasjid.wear.ui.settings.MinutesPage
import com.kelownamasjid.wear.ui.settings.ReminderPage
import com.kelownamasjid.wear.ui.test.TestAlertScreen

enum class Page { MAIN, ATHAN, REMINDER, MINUTES, ALERT_TYPE, CALCULATION, LANGUAGE, TEST }

/** All pages of the app. A swipe or back closes the one on top. */
@Composable
fun AppPages() {
    val controller = rememberSwipeDismissableNavController()
    val open = { page: Page ->
        // A second tap while the page opens must not open it twice
        controller.navigate(page.name) { launchSingleTop = true }
    }
    SwipeDismissableNavHost(controller, startDestination = Page.MAIN.name) {
        for (page in Page.entries) {
            composable(page.name) {
                when (page) {
                    Page.MAIN -> MainScreen(open)
                    Page.ATHAN -> AthanPage()
                    Page.REMINDER -> ReminderPage(openMinutes = { open(Page.MINUTES) })
                    Page.MINUTES -> MinutesPage()
                    Page.ALERT_TYPE -> AlertTypePage()
                    Page.CALCULATION -> CalculationPage()
                    Page.LANGUAGE -> LanguagePage()
                    Page.TEST -> TestAlertScreen()
                }
            }
        }
    }
}

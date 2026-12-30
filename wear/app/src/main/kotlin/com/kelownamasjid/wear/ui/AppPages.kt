package com.kelownamasjid.wear.ui

import androidx.compose.runtime.Composable
import androidx.wear.compose.navigation.SwipeDismissableNavHost
import androidx.wear.compose.navigation.composable
import androidx.wear.compose.navigation.rememberSwipeDismissableNavController
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.REMINDER_PRAYERS
import com.kelownamasjid.wear.ui.main.MainScreen
import com.kelownamasjid.wear.ui.settings.AlertTypePage
import com.kelownamasjid.wear.ui.settings.AthanPage
import com.kelownamasjid.wear.ui.settings.CalculationPage
import com.kelownamasjid.wear.ui.settings.HijriPage
import com.kelownamasjid.wear.ui.settings.IftarPage
import com.kelownamasjid.wear.ui.settings.LanguagePage
import com.kelownamasjid.wear.ui.settings.MinutesPage
import com.kelownamasjid.wear.ui.settings.PausePage
import com.kelownamasjid.wear.ui.settings.ReminderPage
import com.kelownamasjid.wear.ui.test.TestAlertScreen

enum class Page { MAIN, PAUSE, ATHAN, REMINDER, ALERT_TYPE, CALCULATION, IFTAR, HIJRI, LANGUAGE, TEST }

/** All pages of the app. A swipe or back closes the one on top. */
@Composable
fun AppPages() {
    val controller = rememberSwipeDismissableNavController()
    fun open(route: String) {
        // A second tap while the page opens must not open it twice
        controller.navigate(route) { launchSingleTop = true }
    }
    SwipeDismissableNavHost(controller, startDestination = Page.MAIN.name) {
        for (page in Page.entries) {
            composable(page.name) {
                when (page) {
                    Page.MAIN -> MainScreen(openPage = { open(it.name) })
                    Page.PAUSE -> PausePage(onDone = { controller.popBackStack(Page.MAIN.name, inclusive = false) })
                    Page.ATHAN -> AthanPage()
                    Page.REMINDER -> ReminderPage(openPrayer = { open(reminderRoute(it)) })
                    Page.ALERT_TYPE -> AlertTypePage()
                    Page.CALCULATION -> CalculationPage()
                    Page.IFTAR -> IftarPage()
                    Page.HIJRI -> HijriPage()
                    Page.LANGUAGE -> LanguagePage()
                    Page.TEST -> TestAlertScreen()
                }
            }
        }
        for (prayer in REMINDER_PRAYERS) {
            composable(reminderRoute(prayer)) { MinutesPage(prayer) }
        }
    }
}

private fun reminderRoute(prayer: PrayerId) = "${Page.REMINDER.name}/${prayer.name}"

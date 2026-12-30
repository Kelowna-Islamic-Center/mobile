package com.kelownamasjid.wear.ui.settings

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnScope
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.time.HijriDate
import com.kelownamasjid.wear.ui.Page
import com.kelownamasjid.wear.ui.formatHijriDate

/** One entry for each page of the settings, for the end of the main list. */
fun TransformingLazyColumnScope.settingsEntries(
    settings: Settings,
    hijri: HijriDate?,
    openPage: (Page) -> Unit,
    modifier: Modifier,
) {
    fun entry(page: Page, title: Int, value: @Composable () -> String) = item(key = page) {
        SettingButton(stringResource(title), value(), { openPage(page) }, modifier)
    }
    item(key = "settings") { ListHeader { Text(stringResource(R.string.settings)) } }
    entry(Page.ATHAN, R.string.athan) { LocalContext.current.athanSummary(settings) }
    entry(Page.REMINDER, R.string.reminder) { LocalContext.current.reminderSummary(settings) }
    entry(Page.ALERT_TYPE, R.string.alert_type) { stringResource(settings.alertType.nameId) }
    entry(Page.CALCULATION, R.string.calculation) { stringResource(settings.calculationMethod.nameId) }
    entry(Page.IFTAR, R.string.iftar_countdown) { stringResource(settings.iftarCountdown.nameId) }
    entry(Page.HIJRI, R.string.hijri_date) { hijri?.let { LocalContext.current.formatHijriDate(it) }.orEmpty() }
    entry(Page.LANGUAGE, R.string.language) { stringResource(settings.language.nameId) }
    entry(Page.TEST, R.string.test_alert) { stringResource(R.string.try_it_now) }
}

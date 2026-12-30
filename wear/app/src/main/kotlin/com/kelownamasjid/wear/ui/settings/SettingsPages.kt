package com.kelownamasjid.wear.ui.settings

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnState
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.MINUTES_BEFORE_CHOICES
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.ui.theme.WarningText

@Composable
fun AthanPage(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(R.string.athan, listState) { settings, change ->
        prayerSwitches(settings.athans) { prayers -> change { it.copy(athans = prayers) } }
        item { Note(stringResource(R.string.duhr_note)) }
    }

@Composable
fun ReminderPage(openMinutes: () -> Unit, listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(R.string.reminder, listState) { settings, change ->
        item {
            SettingButton(
                title = stringResource(R.string.minutes_before),
                value = LocalContext.current.formatMinutes(settings.minutesBefore),
                onClick = openMinutes,
            )
        }
        prayerSwitches(settings.reminders) { prayers -> change { it.copy(reminders = prayers) } }
        item { Note(stringResource(R.string.duhr_note)) }
    }

@Composable
fun MinutesPage(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(R.string.minutes_before, listState) { settings, change ->
        items(MINUTES_BEFORE_CHOICES.size) { index ->
            val minutes = MINUTES_BEFORE_CHOICES[index]
            Choice(
                title = LocalContext.current.formatMinutes(minutes),
                isSelected = settings.minutesBefore == minutes,
                onSelect = { change { it.copy(minutesBefore = minutes) } },
            )
        }
    }

@Composable
fun AlertTypePage(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(R.string.alert_type, listState) { settings, change ->
        items(AlertType.entries.size) { index ->
            val type = AlertType.entries[index]
            Choice(
                title = stringResource(type.nameId),
                isSelected = settings.alertType == type,
                onSelect = { change { it.copy(alertType = type) } },
                detail = stringResource(
                    if (type == AlertType.VIBRATE) R.string.default_choice else R.string.uses_alarm_volume,
                ),
            )
        }
    }

@Composable
fun CalculationPage(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(R.string.calculation, listState) { settings, change ->
        items(CalculationMethod.entries.size) { index ->
            val method = CalculationMethod.entries[index]
            Choice(
                title = stringResource(method.nameId),
                isSelected = settings.calculationMethod == method,
                onSelect = { change { it.copy(calculationMethod = method) } },
                detail = stringResource(
                    if (method == CalculationMethod.HANAFI) R.string.default_choice else R.string.hanbali_others,
                ),
            )
        }
        item { CalculationNote(settings.calculationMethod) }
    }

/** Downloads the times for [method], and says if they still are for the other one. */
@Composable
private fun CalculationNote(method: CalculationMethod) {
    val times = LocalContext.current.appData.prayerTimes
    val isUpdating by times.isUpdating.collectAsStateWithLifecycle()
    LaunchedEffect(method) { times.updateIfNeeded() }
    when {
        isUpdating -> Note(stringResource(R.string.updating))
        times.needsUpdate() -> Note(stringResource(R.string.connect_to_update), WarningText)
        else -> Note(stringResource(R.string.calculation_note))
    }
}

@Composable
fun LanguagePage(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(R.string.language, listState) { settings, change ->
        items(Language.entries.size) { index ->
            val language = Language.entries[index]
            Choice(
                title = stringResource(language.nameId),
                isSelected = settings.language == language,
                onSelect = { change { it.copy(language = language) } },
            )
        }
    }

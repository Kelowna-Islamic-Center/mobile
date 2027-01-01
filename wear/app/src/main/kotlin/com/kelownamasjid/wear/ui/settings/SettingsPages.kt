package com.kelownamasjid.wear.ui.settings

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnState
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.AlertType
import com.kelownamasjid.wear.data.CalculationMethod
import com.kelownamasjid.wear.data.HIJRI_CORRECTIONS
import com.kelownamasjid.wear.data.IftarCountdown
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.MINUTES_BEFORE_CHOICES
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.REMINDER_PRAYERS
import com.kelownamasjid.wear.time.Timetable
import com.kelownamasjid.wear.time.hijriDate
import com.kelownamasjid.wear.ui.formatHijriDate
import com.kelownamasjid.wear.ui.main.currentTime
import com.kelownamasjid.wear.ui.nameId
import com.kelownamasjid.wear.ui.theme.WarningText

@Composable
fun AthanPage(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(R.string.athan, listState) { settings, change ->
        prayerSwitches(settings.athans) { prayers -> change { it.copy(athans = prayers) } }
        item { Note(stringResource(R.string.athan_friday_note)) }
    }

/** One row for each prayer, because a switch and the minutes together don't fit. */
@Composable
fun ReminderPage(
    openPrayer: (PrayerId) -> Unit,
    listState: TransformingLazyColumnState = rememberTransformingLazyColumnState(),
) = SettingsPage(R.string.reminder, listState) { settings, _ ->
    items(REMINDER_PRAYERS.size) { index ->
        val prayer = REMINDER_PRAYERS[index]
        SettingButton(
            title = stringResource(prayer.nameId),
            value = LocalContext.current.reminderSummary(settings, prayer),
            onClick = { openPrayer(prayer) },
        )
    }
    item { Note(stringResource(R.string.reminder_friday_note)) }
}

/** When the reminder for [prayer] comes, or off. */
@Composable
fun MinutesPage(prayer: PrayerId, listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(prayer.nameId, listState) { settings, change ->
        val choices = listOf(null) + MINUTES_BEFORE_CHOICES
        items(choices.size) { index ->
            val minutes = choices[index]
            Choice(
                title = minutes?.let { LocalContext.current.formatMinutes(it) } ?: stringResource(R.string.off),
                isSelected = minutes == settings.minutesBefore(prayer).takeIf { prayer in settings.reminders },
                onSelect = { change { it.withReminder(prayer, minutes) } },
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
        times.needsUpdate() -> Note(stringResource(R.string.connect_to_internet), WarningText)
        else -> Note(stringResource(R.string.calculation_note))
    }
}

@Composable
fun IftarPage(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) =
    SettingsPage(R.string.iftar_countdown, listState) { settings, change ->
        items(IftarCountdown.entries.size) { index ->
            val choice = IftarCountdown.entries[index]
            Choice(
                title = stringResource(choice.nameId),
                isSelected = settings.iftarCountdown == choice,
                onSelect = { change { it.copy(iftarCountdown = choice) } },
                detail = if (choice == IftarCountdown.RAMADAN) stringResource(R.string.default_choice) else null,
            )
        }
        item { Note(stringResource(R.string.iftar_note)) }
    }

/** Shows the date of today for each correction. */
@Composable
fun HijriPage(listState: TransformingLazyColumnState = rememberTransformingLazyColumnState()) {
    val context = LocalContext.current
    val days by context.appData.prayerTimes.days.collectAsStateWithLifecycle()
    val timetable = remember(days) { Timetable(days) }
    val now = currentTime(timetable)
    SettingsPage(R.string.hijri_date, listState) { settings, change ->
        items(HIJRI_CORRECTIONS.size) { index ->
            val correction = HIJRI_CORRECTIONS[index]
            Choice(
                title = stringResource(
                    when (correction) {
                        -1 -> R.string.hijri_earlier
                        1 -> R.string.hijri_later
                        else -> R.string.hijri_not_corrected
                    },
                ),
                isSelected = settings.hijriCorrection == correction,
                onSelect = { change { it.copy(hijriCorrection = correction) } },
                detail = timetable.hijriDate(now, correction)?.let { LocalContext.current.formatHijriDate(it) },
            )
        }
        item { Note(stringResource(R.string.hijri_note)) }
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

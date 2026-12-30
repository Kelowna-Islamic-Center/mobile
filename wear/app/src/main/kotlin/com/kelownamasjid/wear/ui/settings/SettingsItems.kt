package com.kelownamasjid.wear.ui.settings

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnItemScope
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnScope
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnState
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.RadioButton
import androidx.wear.compose.material3.RadioButtonDefaults
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SwitchButton
import androidx.wear.compose.material3.SwitchButtonDefaults
import androidx.wear.compose.material3.Text
import com.kelownamasjid.wear.data.Settings
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.ATHAN_PRAYERS
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.ui.EdgeCard
import com.kelownamasjid.wear.ui.nameId
import com.kelownamasjid.wear.ui.theme.SettingValue

/** A page with [title] at the top, for [items] that show and change the settings. */
@Composable
internal fun SettingsPage(
    title: Int,
    listState: TransformingLazyColumnState,
    items: TransformingLazyColumnScope.(settings: Settings, change: ((Settings) -> Settings) -> Unit) -> Unit,
) {
    val store = LocalContext.current.appData.settings
    val settings by store.flow.collectAsStateWithLifecycle()
    ScreenScaffold(scrollState = listState) { padding ->
        TransformingLazyColumn(state = listState, contentPadding = padding) {
            item { ListHeader { Text(stringResource(title)) } }
            items(settings, store::update)
        }
    }
}

/** Opens a page. Shows the current [value] below the [title]. */
@Composable
internal fun TransformingLazyColumnItemScope.SettingButton(
    title: String,
    value: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) = EdgeCard(modifier) { card, transformation ->
    Button(
        onClick = onClick,
        modifier = card,
        transformation = transformation,
        colors = ButtonDefaults.filledTonalButtonColors(secondaryContentColor = SettingValue),
        secondaryLabel = { Text(value) },
        label = { Text(title) },
    )
}

/** Does something at once. */
@Composable
internal fun TransformingLazyColumnItemScope.ActionButton(text: String, onClick: () -> Unit) = EdgeCard { card, transformation ->
    Button(onClick, card, colors = ButtonDefaults.filledTonalButtonColors(), transformation = transformation) { Text(text) }
}

/** One of several choices. */
@Composable
internal fun TransformingLazyColumnItemScope.Choice(
    title: String,
    isSelected: Boolean,
    onSelect: () -> Unit,
    detail: String? = null,
) = EdgeCard { card, transformation ->
    val cardColor = MaterialTheme.colorScheme.surfaceContainer
    RadioButton(
        selected = isSelected,
        onSelect = onSelect,
        modifier = card,
        transformation = transformation,
        colors = RadioButtonDefaults.radioButtonColors(
            selectedContainerColor = cardColor,
            selectedContentColor = MaterialTheme.colorScheme.onSurface,
            selectedSecondaryContentColor = SettingValue,
            selectedControlColor = MaterialTheme.colorScheme.primary,
            unselectedContainerColor = cardColor,
            unselectedSecondaryContentColor = SettingValue,
        ),
        secondaryLabel = detail?.let { { Text(it) } },
        label = { Text(title) },
    )
}

/** A switch for each prayer that has an athan. [selected] are those that are on. */
internal fun TransformingLazyColumnScope.prayerSwitches(selected: Set<PrayerId>, onChange: (Set<PrayerId>) -> Unit) {
    items(ATHAN_PRAYERS.size) { index ->
        val prayer = ATHAN_PRAYERS[index]
        PrayerSwitch(prayer, isOn = prayer in selected) { isOn ->
            onChange(if (isOn) selected + prayer else selected - prayer)
        }
    }
}

@Composable
private fun TransformingLazyColumnItemScope.PrayerSwitch(
    prayer: PrayerId,
    isOn: Boolean,
    onChange: (Boolean) -> Unit,
) = EdgeCard { card, transformation ->
    val cardColor = MaterialTheme.colorScheme.surfaceContainer
    val accent = MaterialTheme.colorScheme.primary
    SwitchButton(
        checked = isOn,
        onCheckedChange = onChange,
        modifier = card,
        transformation = transformation,
        colors = SwitchButtonDefaults.switchButtonColors(
            checkedContainerColor = cardColor,
            checkedContentColor = MaterialTheme.colorScheme.onSurface,
            checkedThumbColor = SwitchThumb,
            checkedThumbIconColor = accent,
            checkedTrackColor = accent,
            checkedTrackBorderColor = accent,
            uncheckedContainerColor = cardColor,
        ),
        label = { Text(stringResource(prayer.nameId)) },
    )
}

@Composable
internal fun Note(text: String, color: Color = MaterialTheme.colorScheme.onSurfaceVariant) {
    Text(
        text = text,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp),
        color = color,
        textAlign = TextAlign.Center,
        style = MaterialTheme.typography.bodySmall,
    )
}

private val SwitchThumb = Color(0xFF0B3D20)

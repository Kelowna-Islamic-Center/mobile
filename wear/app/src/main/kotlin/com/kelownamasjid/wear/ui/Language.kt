package com.kelownamasjid.wear.ui

import android.content.Context
import android.content.ContextWrapper
import android.content.res.Configuration
import android.content.res.Resources
import android.view.View
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.Language
import com.kelownamasjid.wear.data.appData
import com.kelownamasjid.wear.time.PrayerId
import java.util.Locale

private const val ARABIC = "ar"

/**
 * A context whose texts are in [language]. For everything outside Compose, such as notifications.
 * SYSTEM is the language of the watch, or English if the app doesn't have it.
 */
fun Context.inLanguage(language: Language): Context {
    val isArabic = when (language) {
        // Not this context, it may already be in another language
        Language.SYSTEM -> Resources.getSystem().configuration.locales[0].language == ARABIC
        Language.ENGLISH -> false
        Language.ARABIC -> true
    }
    val change = Configuration().apply { setLocale(if (isArabic) Locale.forLanguageTag(ARABIC) else Locale.ENGLISH) }
    return LanguageContext(this, createConfigurationContext(change).resources)
}

/** Keeps the context it wraps, so that Compose still finds the activity. */
private class LanguageContext(base: Context, private val localized: Resources) : ContextWrapper(base) {
    override fun getResources(): Resources = localized
}

/** Shows [content] in the language of the settings, from right to left in Arabic. */
@Composable
fun InAppLanguage(content: @Composable () -> Unit) {
    val settings by LocalContext.current.appData.settings.flow.collectAsStateWithLifecycle()
    InLanguage(settings.language, content)
}

@Composable
fun InLanguage(language: Language, content: @Composable () -> Unit) {
    val base = LocalContext.current
    val baseConfiguration = LocalConfiguration.current
    val context = remember(base, baseConfiguration, language) { base.inLanguage(language) }
    val configuration = context.resources.configuration
    CompositionLocalProvider(
        LocalContext provides context,
        LocalConfiguration provides configuration,
        LocalLayoutDirection provides
            if (configuration.layoutDirection == View.LAYOUT_DIRECTION_RTL) LayoutDirection.Rtl else LayoutDirection.Ltr,
        content = content,
    )
}

@get:StringRes
val PrayerId.nameId: Int
    get() = when (this) {
        PrayerId.FAJR -> R.string.prayer_fajr
        PrayerId.SHUROOQ -> R.string.prayer_shurooq
        PrayerId.DUHR -> R.string.prayer_duhr
        PrayerId.ASR -> R.string.prayer_asr
        PrayerId.MAGHRIB -> R.string.prayer_maghrib
        PrayerId.ISHA -> R.string.prayer_isha
        PrayerId.JUMUAH -> R.string.prayer_jumuah
    }

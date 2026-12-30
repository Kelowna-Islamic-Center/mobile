package com.kelownamasjid.wear.tile

import android.content.Context
import android.os.Build
import androidx.annotation.ColorInt
import androidx.wear.protolayout.ActionBuilders.AndroidActivity
import androidx.wear.protolayout.ActionBuilders.LaunchAction
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders.Box
import androidx.wear.protolayout.LayoutElementBuilders.Column
import androidx.wear.protolayout.LayoutElementBuilders.FONT_WEIGHT_BOLD
import androidx.wear.protolayout.LayoutElementBuilders.FONT_WEIGHT_NORMAL
import androidx.wear.protolayout.LayoutElementBuilders.FontStyle
import androidx.wear.protolayout.LayoutElementBuilders.LayoutElement
import androidx.wear.protolayout.LayoutElementBuilders.SpanText
import androidx.wear.protolayout.LayoutElementBuilders.Spacer
import androidx.wear.protolayout.LayoutElementBuilders.Spannable
import androidx.wear.protolayout.LayoutElementBuilders.Text
import androidx.wear.protolayout.ModifiersBuilders.Clickable
import androidx.wear.protolayout.ModifiersBuilders.Modifiers
import androidx.wear.protolayout.ModifiersBuilders.Padding
import androidx.wear.protolayout.ModifiersBuilders.Semantics
import androidx.wear.protolayout.TypeBuilders.StringProp
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.glances.formatTimeParts
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.nameId

// The colours of PrayerTimesTheme
private const val ACCENT = 0xFF6FDD97.toInt()
private const val TEXT = 0xFFEEF3EE.toInt()
private const val MUTED_TEXT = 0xFFA3B0A6.toInt()

/** The texts are in the language of this context. */
internal fun Context.nextPrayerLayout(next: PrayerMoment): LayoutElement {
    val title = getString(R.string.next_prayer)
    val name = getString(next.prayer.nameId)
    val nameAndTime = getString(R.string.prayer_and_time, name, formatTime(next.at))
    val column = Column.Builder()
        .addContent(text(title, 15f, FONT_WEIGHT_NORMAL, MUTED_TEXT))
        .addContent(space(12f))
        .addContent(text(name, 30f, FONT_WEIGHT_BOLD, ACCENT))
        .addContent(time(next))
        .build()
    return wholeTile(column, getString(R.string.label_and_value, title, nameAndTime), bottomPadding = 32f)
}

internal fun Context.openAppLayout(): LayoutElement {
    val message = getString(R.string.open_app)
    return wholeTile(text(message, 16f, FONT_WEIGHT_NORMAL, TEXT, maxLines = 5), message, bottomPadding = 0f)
}

/** One text and not a row, because a row follows the language of the watch and not of the app. */
private fun Context.time(next: PrayerMoment): LayoutElement {
    val (time, period) = formatTimeParts(next.at)
    fun span(text: String, size: Float, weight: Int) =
        SpanText.Builder().setText(text).setFontStyle(fontStyle(size, weight, TEXT)).build()
    return Spannable.Builder()
        .addSpan(span(time, timeSize(), FONT_WEIGHT_BOLD))
        .apply { if (period.isNotEmpty()) addSpan(span(" $period", 20f, FONT_WEIGHT_NORMAL)) }
        .build()
}

/** Before Android 14 the font size of the watch also enlarges what is large already, and PM would no longer fit. */
private fun Context.timeSize(): Float {
    val size = 42f
    return if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) size / resources.configuration.fontScale else size
}

private fun Context.wholeTile(content: LayoutElement, description: String, bottomPadding: Float): LayoutElement {
    val openApp = AndroidActivity.Builder().setPackageName(packageName).setClassName(MainActivity::class.java.name).build()
    val modifiers = Modifiers.Builder()
        .setClickable(Clickable.Builder().setOnClick(LaunchAction.Builder().setAndroidActivity(openApp).build()).build())
        .setSemantics(Semantics.Builder().setContentDescription(StringProp.Builder(description).build()).build())
        .setPadding(Padding.Builder().setStart(dp(12f)).setEnd(dp(12f)).setBottom(dp(bottomPadding)).build())
        .build()
    return Box.Builder().setWidth(expand()).setHeight(expand()).setModifiers(modifiers).addContent(content).build()
}

private fun text(text: String, size: Float, weight: Int, @ColorInt color: Int, maxLines: Int = 1): LayoutElement =
    Text.Builder().setText(text).setFontStyle(fontStyle(size, weight, color)).setMaxLines(maxLines).build()

private fun fontStyle(size: Float, weight: Int, @ColorInt color: Int) =
    FontStyle.Builder().setSize(sp(size)).setWeight(weight).setColor(argb(color)).build()

private fun space(height: Float) = Spacer.Builder().setHeight(dp(height)).build()

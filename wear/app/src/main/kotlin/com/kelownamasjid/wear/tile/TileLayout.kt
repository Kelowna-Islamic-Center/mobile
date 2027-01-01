package com.kelownamasjid.wear.tile

import android.content.Context
import android.content.res.Resources
import android.os.Build
import android.util.TypedValue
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
import androidx.wear.protolayout.LayoutElementBuilders.Image
import androidx.wear.protolayout.LayoutElementBuilders.LayoutElement
import androidx.wear.protolayout.LayoutElementBuilders.Row
import androidx.wear.protolayout.LayoutElementBuilders.SpanText
import androidx.wear.protolayout.LayoutElementBuilders.Spacer
import androidx.wear.protolayout.LayoutElementBuilders.Spannable
import androidx.wear.protolayout.LayoutElementBuilders.Text
import androidx.wear.protolayout.LayoutElementBuilders.VERTICAL_ALIGN_CENTER
import androidx.wear.protolayout.ModifiersBuilders.Clickable
import androidx.wear.protolayout.ModifiersBuilders.Modifiers
import androidx.wear.protolayout.ModifiersBuilders.Padding
import androidx.wear.protolayout.ModifiersBuilders.Semantics
import androidx.wear.protolayout.ProtoLayoutScope
import androidx.wear.protolayout.ResourceBuilders.AndroidImageResourceByResId
import androidx.wear.protolayout.ResourceBuilders.ImageResource
import androidx.wear.protolayout.TypeBuilders.StringProp
import androidx.wear.protolayout.expression.DynamicBuilders.DynamicInstant
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.glances.formatTimeParts
import com.kelownamasjid.wear.time.PrayerId
import com.kelownamasjid.wear.time.PrayerMoment
import com.kelownamasjid.wear.ui.MainActivity
import com.kelownamasjid.wear.ui.formatTime
import com.kelownamasjid.wear.ui.main.DayRow
import com.kelownamasjid.wear.ui.main.RowStatus
import com.kelownamasjid.wear.ui.nameId

// The colours of PrayerTimesTheme
private const val ACCENT = 0xFF6FDD97.toInt()
private const val TEXT = 0xFFEEF3EE.toInt()
private const val MUTED_TEXT = 0xFFA3B0A6.toInt()
private const val PAST_TEXT = 0xFF8B978E.toInt()

/** The five prayers of the day. On Fridays Jumuah takes the place of Duhr. */
internal fun prayersOfDay(rows: List<DayRow>): List<DayRow> {
    val replaced = if (rows.any { it.moment.prayer == PrayerId.JUMUAH }) PrayerId.DUHR else null
    return rows.filter { it.moment.prayer != PrayerId.SHUROOQ && it.moment.prayer != replaced }
}

/** The texts are in the language of this context. */
internal fun Context.nextPrayerLayout(
    scope: ProtoLayoutScope,
    next: PrayerMoment,
    day: List<DayRow>,
    areTimesRight: Boolean,
    clock: DynamicInstant?,
): LayoutElement {
    fun nameAndTime(moment: PrayerMoment) =
        getString(R.string.prayer_and_time, getString(moment.prayer.nameId), formatTime(moment.at))
    val description = listOfNotNull(
        getString(R.string.label_and_value, getString(R.string.next_prayer), nameAndTime(next)),
        getString(R.string.times_not_right).takeUnless { areTimesRight },
    ) + day.map { nameAndTime(it.moment) }

    val column = Column.Builder()
        .addContent(name(scope, next, areTimesRight))
        .addContent(time(next))
    if (clock != null) {
        val countdown = Text.Builder()
            .setText(countdown(next.at, clock))
            .setLayoutConstraintsForDynamicText(countdownRoom())
            .setFontStyle(fontStyle(16f, FONT_WEIGHT_NORMAL, MUTED_TEXT))
            .build()
        column.addContent(countdown)
    }
    day.chunked(3).forEach { column.addContent(space(6f)).addContent(row(it)) }
    return wholeTile(column.build(), description.joinToString(". "), bottomPadding = 4f)
}

internal fun Context.openAppLayout(): LayoutElement {
    val message = getString(R.string.open_app)
    val text = Text.Builder().setText(message).setFontStyle(fontStyle(18f, FONT_WEIGHT_NORMAL, TEXT)).setMaxLines(5).build()
    return wholeTile(text, message, bottomPadding = 0f)
}

private fun Context.name(scope: ProtoLayoutScope, next: PrayerMoment, areTimesRight: Boolean): LayoutElement {
    val name = text(getString(next.prayer.nameId), 25f, FONT_WEIGHT_BOLD, ACCENT, height = 31f)
    if (areTimesRight) return name
    val picture = AndroidImageResourceByResId.Builder().setResourceId(R.drawable.ic_warning).build()
    val sign = Image.Builder(scope)
        .setImageResource(ImageResource.Builder().setAndroidResourceByResId(picture).build(), "warning")
        .setWidth(scaled(20f))
        .setHeight(scaled(20f))
        .build()
    val space = Spacer.Builder().setWidth(scaled(6f)).build()
    return rowOf(listOf(name, space, sign))
}

/** One text and not a row, so that the order is right in both languages. */
private fun Context.time(next: PrayerMoment): LayoutElement {
    val (time, period) = formatTimeParts(next.at)
    val spans = listOf(span(time, 40f, FONT_WEIGHT_BOLD, TEXT), span(" $period", 19f, FONT_WEIGHT_NORMAL, TEXT))
    return line(if (period.isEmpty()) spans.take(1) else spans, height = 46f)
}

/** Each prayer above its time. No room for AM or PM. */
private fun Context.row(prayers: List<DayRow>): LayoutElement = rowOf(
    prayers.map {
        val color = when (it.status) {
            RowStatus.PAST -> PAST_TEXT
            RowStatus.NEXT -> ACCENT
            RowStatus.LATER -> TEXT
        }
        val weight = if (it.status == RowStatus.NEXT) FONT_WEIGHT_BOLD else FONT_WEIGHT_NORMAL
        Column.Builder()
            .setWidth(scaled(64f))
            .addContent(text(getString(it.moment.prayer.nameId), 14f, weight, color, height = 18f))
            .addContent(text(formatTimeParts(it.moment.at).first, 15f, weight, color, height = 18f))
            .build()
    },
)

/** A row starts on the side where the watch's language starts, which may not be the app's. */
private fun Context.rowOf(content: List<LayoutElement>): LayoutElement {
    val isSameDirection =
        resources.configuration.layoutDirection == Resources.getSystem().configuration.layoutDirection
    val row = Row.Builder().setVerticalAlignment(VERTICAL_ALIGN_CENTER)
    (if (isSameDirection) content else content.reversed()).forEach(row::addContent)
    return row.build()
}

private fun Context.wholeTile(content: LayoutElement, description: String, bottomPadding: Float): LayoutElement {
    val openApp = AndroidActivity.Builder().setPackageName(packageName).setClassName(MainActivity::class.java.name).build()
    val modifiers = Modifiers.Builder()
        .setClickable(Clickable.Builder().setOnClick(LaunchAction.Builder().setAndroidActivity(openApp).build()).build())
        .setSemantics(Semantics.Builder().setContentDescription(StringProp.Builder(description).build()).build())
        .setPadding(Padding.Builder().setStart(dp(12f)).setEnd(dp(12f)).setBottom(scaled(bottomPadding)).build())
        .build()
    return Box.Builder().setWidth(expand()).setHeight(expand()).setModifiers(modifiers).addContent(content).build()
}

private fun Context.text(text: String, size: Float, weight: Int, @ColorInt color: Int, height: Float): LayoutElement =
    line(listOf(span(text, size, weight, color)), height)

private fun Context.span(text: String, size: Float, weight: Int, @ColorInt color: Int) =
    SpanText.Builder().setText(text).setFontStyle(fontStyle(size, weight, color)).build()

/** Not a Text: that ignores the height if it is less than the font wants, and Arabic wants more than there is room for. */
private fun Context.line(spans: List<SpanText>, height: Float): LayoutElement =
    Spannable.Builder().apply { spans.forEach(::addSpan) }.setLineHeight(sp(scaledSp(height))).build()

private fun Context.fontStyle(size: Float, weight: Int, @ColorInt color: Int) =
    FontStyle.Builder().setSize(sp(scaledSp(size))).setWeight(weight).setColor(argb(color)).build()

private fun Context.space(height: Float) = Spacer.Builder().setHeight(scaled(height)).build()

/** All sizes are for the larger watch, 225 dp wide. Everything keeps its proportions on the smaller one. */
private fun Context.scaled(size: Float) = dp(scale(size))

private fun Context.scale(size: Float) = size * resources.configuration.screenWidthDp / 225

/** Everything must fit without scrolling, so letters only grow a little with the font size of the watch. */
private fun Context.scaledSp(size: Float): Float {
    val metrics = resources.displayMetrics
    val pixels = scale(size) * resources.configuration.fontScale.coerceAtMost(MAX_FONT_SCALE) * metrics.density
    return if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
        pixels / (metrics.density * resources.configuration.fontScale)
    } else {
        TypedValue.convertPixelsToDimension(TypedValue.COMPLEX_UNIT_SP, pixels, metrics)
    }
}

private const val MAX_FONT_SCALE = 1.1f

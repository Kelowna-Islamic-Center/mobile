package com.kelownamasjid.wear.ui

import android.app.Application
import android.content.Context
import android.view.View
import com.kelownamasjid.wear.R
import com.kelownamasjid.wear.data.Language
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class LanguageTest {
    private val context: Application = RuntimeEnvironment.getApplication()

    private fun assertLanguage(isArabic: Boolean, context: Context) {
        assertEquals(if (isArabic) "إيقاف" else "Stop", context.getString(R.string.stop))
        assertEquals(
            if (isArabic) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR,
            context.resources.configuration.layoutDirection,
        )
    }

    @Test
    fun `the chosen language wins over the watch's`() {
        for (watch in listOf("+en", "+ar", "+de")) {
            RuntimeEnvironment.setQualifiers(watch)
            assertLanguage(false, context.inLanguage(Language.ENGLISH))
            assertLanguage(true, context.inLanguage(Language.ARABIC))
            assertLanguage(true, context.inLanguage(Language.ENGLISH).inLanguage(Language.ARABIC))
        }
    }

    @Test
    fun `otherwise it is the watch's, or English from left to right`() {
        for ((watch, isArabic) in mapOf("+ar" to true, "+ar-rEG" to true, "+en" to false, "+de" to false, "+fa" to false)) {
            RuntimeEnvironment.setQualifiers(watch)
            assertLanguage(isArabic, context.inLanguage(Language.SYSTEM))
        }
    }

    @Test
    fun `minutes have the right Arabic plural`() {
        val arabic = context.inLanguage(Language.ARABIC).resources
        fun minutes(count: Int) = arabic.getQuantityString(R.plurals.in_minutes, count, count.toString())
        assertEquals("بعد دقيقة واحدة", minutes(1))
        assertEquals("بعد دقيقتين", minutes(2))
        assertEquals("بعد 5 دقائق", minutes(5))
        assertEquals("بعد 10 دقائق", minutes(10))
        assertEquals("بعد 15 دقيقة", minutes(15))
        assertEquals("بعد 30 دقيقة", minutes(30))
    }
}

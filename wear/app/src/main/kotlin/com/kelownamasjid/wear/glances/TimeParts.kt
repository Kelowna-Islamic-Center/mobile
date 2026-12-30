package com.kelownamasjid.wear.glances

import android.content.Context
import com.kelownamasjid.wear.ui.formatTime
import java.time.Instant

/** "3:19" and "PM", or "15:19" and an empty text. */
fun Context.formatTimeParts(at: Instant): Pair<String, String> =
    formatTime(at).let { it.substringBefore(' ') to it.substringAfter(' ', "") }

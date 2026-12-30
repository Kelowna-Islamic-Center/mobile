package com.kelownamasjid.wear.ui

import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material3.Text

/** The [height] is fixed, because Arabic letters would take more and push other lines out of the round screen. */
@Composable
fun FixedLine(text: AnnotatedString, color: Color, size: Int, height: Int, weight: FontWeight = FontWeight.Normal) {
    val lineHeight = with(LocalDensity.current) { height.sp.toDp() }
    Text(
        text = text,
        modifier = Modifier.height(lineHeight).wrapContentHeight(unbounded = true),
        color = color,
        fontSize = size.sp,
        fontWeight = weight,
        maxLines = 1,
    )
}

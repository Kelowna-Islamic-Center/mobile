package com.kelownamasjid.wear.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.wear.compose.foundation.lazy.TransformingLazyColumnItemScope
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight

/** Lets a button in a list shrink at the top and bottom, where the round screen would cut off its corners. */
@Composable
fun TransformingLazyColumnItemScope.EdgeCard(
    modifier: Modifier = Modifier,
    button: @Composable (Modifier, SurfaceTransformation) -> Unit,
) {
    val spec = rememberTransformationSpec()
    button(Modifier.transformedHeight(this, spec).then(modifier).fillMaxWidth(), SurfaceTransformation(spec))
}

package com.qinghui.tasks.design

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import com.qinghui.tasks.Ink
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

internal const val QhMinTextContrast = 4.5f

internal fun qhContrastRatio(foreground: Color, background: Color): Float {
    val lighter = max(qhRelativeLuminance(foreground), qhRelativeLuminance(background))
    val darker = min(qhRelativeLuminance(foreground), qhRelativeLuminance(background))
    return (lighter + 0.05f) / (darker + 0.05f)
}

internal fun qhReadableColor(
    preferred: Color,
    background: Color,
    fallback: Color,
): Color = if (qhContrastRatio(preferred, background) >= QhMinTextContrast) preferred else fallback

@Composable
internal fun qhReadableContentColor(
    preferred: Color,
    background: Color,
): Color = qhReadableColor(preferred, background, Ink)

private fun qhRelativeLuminance(color: Color): Float {
    fun channel(value: Float): Float = if (value <= 0.03928f) {
        value / 12.92f
    } else {
        ((value + 0.055f) / 1.055f).pow(2.4f)
    }
    return 0.2126f * channel(color.red) +
        0.7152f * channel(color.green) +
        0.0722f * channel(color.blue)
}

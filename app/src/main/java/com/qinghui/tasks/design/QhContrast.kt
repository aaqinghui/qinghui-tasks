package com.qinghui.tasks.design

import com.qinghui.tasks.BluePressed
import androidx.compose.foundation.border
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.platform.LocalInputModeManager
import com.qinghui.tasks.Blue
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

internal const val QhMinTextContrast = 4.5f
internal const val QhMinOutlineContrast = 3f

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

internal fun qhOutlineColor(
    preferred: Color,
    fill: Color,
    adjacent: Color,
    muted: Color,
    ink: Color,
): Color {
    fun distinguishesBoth(outline: Color): Boolean =
        qhContrastRatio(outline, fill) >= QhMinOutlineContrast &&
            qhContrastRatio(outline, adjacent) >= QhMinOutlineContrast

    // Resolve the edge against its fill before checking either side of the stroke.
    val preferredOutline = preferred.compositeOver(fill)
    return when {
        distinguishesBoth(preferredOutline) -> preferredOutline
        distinguishesBoth(muted) -> muted
        else -> ink
    }
}

@Composable
internal fun qhControlOutline(fill: Color, adjacent: Color, preferred: Color = Muted): Color =
    qhOutlineColor(preferred, fill, adjacent, MutedStrong, Ink)

@Composable
@ReadOnlyComposable
internal fun qhStructuralLine(): Color = lerp(Line, Muted, 0.4f)

@Composable
internal fun qhActionFill(): Color {
    val brand = Blue
    val pressed = BluePressed
    return if (qhContrastRatio(Color.White, brand) < QhMinTextContrast &&
        qhContrastRatio(Color.White, pressed) >= QhMinTextContrast) pressed else brand
}

@Composable
internal fun qhAccentContentColor(accent: Color): Color {
    val background = accent.compositeOver(Surface)
    return qhReadableColor(Color.White, background, Color.Black)
}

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

@Composable
internal fun Modifier.qhKeyboardFocusRing(shape: Shape, background: Color): Modifier {
    val keyboard = LocalInputModeManager.current.inputMode == InputMode.Keyboard
    if (!keyboard) return this
    var focused by remember { mutableStateOf(false) }
    return onFocusChanged { focused = it.isFocused }.then(
        if (focused) Modifier.border(QhBorder.focus, qhReadableContentColor(Blue, background), shape)
        else Modifier,
    )
}

package com.qinghui.tasks

import android.content.res.Configuration
import android.provider.Settings
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

internal fun imeRevealFraction(bottom: Int, target: Int, systemBar: Int): Float =
    if (target <= systemBar) 0f else ((bottom - systemBar).toFloat() / (target - systemBar)).coerceIn(0f, 1f)

/** A tap may request both a larger sheet and the IME. The real IME is their shared animation clock. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun qhImeReveal(editing: Boolean, expandNow: Boolean): Float {
    val configuration = LocalConfiguration.current
    val hardware = configuration.keyboard != Configuration.KEYBOARD_NOKEYS &&
        configuration.keyboard != Configuration.KEYBOARD_UNDEFINED &&
        configuration.hardKeyboardHidden != Configuration.HARDKEYBOARDHIDDEN_YES
    val context = LocalContext.current
    val software by produceState(true, hardware, context) {
        value = !hardware || withContext(Dispatchers.IO) {
            Settings.Secure.getInt(context.contentResolver, "show_ime_with_hard_keyboard", 0) != 0
        }
    }
    val initiallyEditing = remember { editing }
    var finished by remember(editing) { mutableStateOf(initiallyEditing && editing) }
    var furthest by remember(editing) { mutableFloatStateOf(0f) }
    if (!editing || finished || expandNow || !software) return 1f
    val density = LocalDensity.current
    val bottom = WindowInsets.ime.getBottom(density)
    val target = WindowInsets.imeAnimationTarget.getBottom(density)
    val bar = WindowInsets.navigationBars.getBottom(density)
    val progress = maxOf(furthest, imeRevealFraction(bottom, target, bar))
    SideEffect {
        furthest = progress
        if (progress >= 1f || (progress > 0f && target <= bar)) finished = true
    }
    return progress
}

internal fun Modifier.qhRevealHeight(fraction: Float): Modifier =
    if (fraction >= 1f) this else clipToBounds().layout { measurable, constraints ->
        val child = measurable.measure(constraints)
        val height = (child.height * fraction).roundToInt().coerceIn(constraints.minHeight, constraints.maxHeight)
        layout(child.width, height) { child.placeRelative(0, height - child.height) }
    }

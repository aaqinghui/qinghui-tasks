package com.qinghui.tasks

import android.view.WindowManager
import androidx.core.view.WindowCompat
import androidx.compose.ui.window.DialogWindowProvider
import androidx.compose.ui.platform.LocalView
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Composable

@Composable
internal fun QhInputSheetWindow(drawOwnScrim: Boolean = false, lightStatus: Boolean = false, lightNavigation: Boolean = false) {
    val dialogView = LocalView.current
    SideEffect {
        val window = (dialogView.parent as? DialogWindowProvider)?.window ?: return@SideEffect
        window.setWindowAnimations(0)
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        if (drawOwnScrim) window.clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND)
        val bars = WindowCompat.getInsetsController(window, dialogView)
        bars.isAppearanceLightStatusBars = lightStatus
        if (drawOwnScrim) bars.isAppearanceLightNavigationBars = lightNavigation
    }
}

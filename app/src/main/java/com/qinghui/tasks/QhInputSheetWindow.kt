package com.qinghui.tasks

import android.view.WindowManager
import androidx.core.view.WindowCompat
import androidx.compose.ui.window.DialogWindowProvider
import androidx.compose.ui.platform.LocalView
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Composable

@Composable
internal fun QhInputSheetWindow() {
    val dialogView = LocalView.current
    SideEffect {
        val window = (dialogView.parent as? DialogWindowProvider)?.window ?: return@SideEffect
        window.setWindowAnimations(0)
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        // The modal scrim darkens the status bar in both app themes.
        WindowCompat.getInsetsController(window, dialogView).isAppearanceLightStatusBars = false
    }
}

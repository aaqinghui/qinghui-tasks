package com.qinghui.tasks.design

import androidx.compose.ui.unit.dp

// Mirrors design/tokens.json. Keep Android-only implementation values here so
// page code never invents spacing, radii, control sizes or motion timings.
internal object QhSpacing {
    val xxs = 4.dp
    val xs = 8.dp
    val sm = 12.dp
    val md = 16.dp
    val lg = 20.dp
    val xl = 24.dp
    val xxl = 32.dp
}

internal object QhRadius {
    val sm = 8.dp
    val md = 12.dp
    val lg = 16.dp
    val xl = 22.dp
    val chip = 20.dp
    val input = 14.dp
    val button = 14.dp
    val pill = 28.dp
}

internal object QhControl {
    val minTouch = 48.dp
    val topBarHeight = 56.dp
    val bottomBarHeight = 64.dp
    val taskRowMinHeight = 56.dp
    val calendarCellMinHeight = 78.dp
    val taskCheckTouch = 40.dp
    val taskCheckInner = 21.dp
}

internal object QhMotion {
    const val Press = 100
    const val Quick = 140
    const val Standard = 180
    const val Emphasized = 260
    const val Sheet = 280
}

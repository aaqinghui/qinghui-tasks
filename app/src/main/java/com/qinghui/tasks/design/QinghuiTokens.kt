package com.qinghui.tasks.design

import androidx.compose.ui.unit.dp

// Mirrors design/tokens.json. Keep Android-only implementation values here so
// page code never invents spacing, radii, control sizes or motion timings.
internal object QhSpacing {
    val xxs = 4.dp
    val xs = 8.dp
    val sm = 12.dp
    val md = 16.dp
    val editorDocument = 18.dp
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
    val taskScheduleToolMaxWidth = 132.dp
    val calendarCellMinHeight = 78.dp
    val boardColumnWidth = 205.dp
    val boardModeWidth = 148.dp
    val taskCheckTouch = 40.dp
    val taskCheckInner = 21.dp
    val sheetHandleWidth = 36.dp
    val sheetHandleHeight = 4.dp
    val menuWidth = 216.dp
    val menuMaxWidth = 304.dp
}

internal object QhIconSize {
    val sm = 16.dp
    val md = 20.dp
    val lg = 24.dp
    val xl = 28.dp
}

internal object QhOpacity {
    const val Disabled = 0.38f
    const val Pressed = 0.12f

    /** Modal scrim opacity. Keep equal to design/tokens.json `opacity.overlay`. */
    const val Overlay = 0.32f
}

internal object QhBorder {
    val hairline = 1.dp
    val focus = 1.5.dp
    val selected = 2.dp
}

internal object QhElevation {
    val none = 0.dp
    val card = 1.dp
    val fab = 10.dp
    val sheet = 8.dp
    val dialog = 12.dp
}

internal object QhState {
    const val PressedScale = 0.97f
    const val IconPressedScale = 0.9f
    const val RowPressedAlpha = 0.72f
}

internal object QhMotion {
    const val Press = 100
    const val Quick = 140
    const val Standard = 180
    const val Emphasized = 260
    const val Sheet = 280
}

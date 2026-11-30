package com.qinghui.tasks

import com.qinghui.tasks.interaction.QhInteractionRules

internal fun calendarMonthCellSlotHeight(
    availableHeightPx: Float,
    slotCount: Int,
    gapPx: Float,
): Float = QhInteractionRules.calendarMonthCellSlotHeight(availableHeightPx, slotCount, gapPx)

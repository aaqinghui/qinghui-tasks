// Android entry point for month-cell slot geometry. The formula lives in the shared generated
// QhInteractionRules; never fork it here because the Harmony grid reads the same rules
// (design/parity/interaction-rules.json).
package com.qinghui.tasks

import com.qinghui.tasks.interaction.QhInteractionRules

internal fun calendarMonthCellSlotHeight(
    availableHeightPx: Float,
    slotCount: Int,
    gapPx: Float,
): Float = QhInteractionRules.calendarMonthCellSlotHeight(availableHeightPx, slotCount, gapPx)

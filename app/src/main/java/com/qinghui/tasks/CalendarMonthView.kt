package com.qinghui.tasks

internal fun monthCellVisibleTaskCount(
    availableHeightPx: Float,
    barHeightPx: Float,
    gapPx: Float,
    maximum: Int,
): Int {
    if (availableHeightPx <= 0f || barHeightPx <= 0f || maximum <= 0) return 0
    val rowHeight = barHeightPx + gapPx.coerceAtLeast(0f)
    return ((availableHeightPx + gapPx.coerceAtLeast(0f)) / rowHeight)
        .toInt()
        .coerceIn(0, maximum)
}

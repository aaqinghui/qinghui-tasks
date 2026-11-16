package com.qinghui.tasks

import androidx.compose.runtime.Composable
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhTimePickerDialog
import java.time.LocalDate

@Composable
internal fun QhTaskEditorDatePicker(
    visible: Boolean,
    selectedDate: String,
    fallbackDate: String,
    title: String,
    fallbackWhenInvalid: Boolean = false,
    onDismiss: () -> Unit,
    onSelect: (LocalDate) -> Unit,
    onClear: () -> Unit,
) {
    if (!visible) return
    val initial = if (selectedDate.isBlank()) {
        runCatching { LocalDate.parse(fallbackDate) }.getOrElse { LocalDate.now() }
    } else {
        runCatching { LocalDate.parse(selectedDate) }.getOrElse {
            if (fallbackWhenInvalid) {
                runCatching { LocalDate.parse(fallbackDate) }.getOrElse { LocalDate.now() }
            } else {
                LocalDate.now()
            }
        }
    }
    QhDatePickerDialog(
        initialDate = initial,
        onSelect = onSelect,
        onDismiss = onDismiss,
        title = title,
        allowClear = selectedDate.isNotBlank(),
        onClear = onClear,
    )
}

@Composable
internal fun QhTaskEditorTimePicker(
    visible: Boolean,
    selectedTime: String,
    fallbackHour: Int,
    fallbackMinute: Int,
    title: String = "选择时间",
    onDismiss: () -> Unit,
    onSelect: (hour: Int, minute: Int) -> Unit,
) {
    if (!visible) return
    val pieces = selectedTime.split(":")
    QhTimePickerDialog(
        initialHour = pieces.getOrNull(0)?.toIntOrNull() ?: fallbackHour,
        initialMinute = pieces.getOrNull(1)?.toIntOrNull() ?: fallbackMinute,
        onSelect = onSelect,
        onDismiss = onDismiss,
        title = title,
    )
}

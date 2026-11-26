package com.qinghui.tasks

import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.QhSpacing

@Composable
internal fun QhTaskDetailText(
    part: TaskTextPart,
    text: String,
    editing: Boolean,
    requestedCaret: Int?,
    viewportHeight: Int,
    style: TextStyle,
    cursorColor: Color,
    onChange: (String) -> Unit,
    onOpen: (Int) -> Unit,
    onFocusHandled: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val isTitle = part == TaskTextPart.Title
    val name = if (isTitle) "任务标题" else "任务描述"
    val hint = if (isTitle) "准备做什么？" else if (editing) "描述" else "添加描述"
    val field = modifier.testTag(if (isTitle) "editor-title" else "editor-note")
        .semantics { contentDescription = name }
    if (editing) {
        val focus = remember { FocusRequester() }
        val keyboard = LocalSoftwareKeyboardController.current
        val relocation = remember { BringIntoViewRequester() }
        var focused by remember { mutableStateOf(false) }
        var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
        var selectionStart by rememberSaveable { mutableIntStateOf(requestedCaret ?: 0) }
        var selectionEnd by rememberSaveable { mutableIntStateOf(selectionStart) }
        var value by remember {
            mutableStateOf(TextFieldValue(text, TextRange(selectionStart.coerceIn(0, text.length), selectionEnd.coerceIn(0, text.length))))
        }
        BasicTextField(
            value = value,
            onValueChange = { next ->
                if (!isTitle || next.text.length <= maxOf(200, text.length)) {
                    value = next
                    selectionStart = next.selection.start
                    selectionEnd = next.selection.end
                    if (next.text != text) onChange(next.text)
                }
            },
            modifier = field.focusRequester(focus).onFocusChanged { focused = it.isFocused }
                .padding(vertical = QhSpacing.xs).fillMaxWidth(),
            textStyle = style.copy(color = Ink), cursorBrush = SolidColor(cursorColor),
            onTextLayout = { layout = it },
            decorationBox = { inner ->
                Box(Modifier.fillMaxWidth().heightIn(min = 26.dp).bringIntoViewRequester(relocation)) {
                    if (value.text.isEmpty()) Text(hint, color = MutedStrong, style = style)
                    inner()
                }
            },
        )
        val caret = if (focused && layout?.layoutInput?.text?.text == value.text) {
            layout?.getCursorRect(value.selection.end)
        } else null
        val margin = with(LocalDensity.current) { QhSpacing.xs.toPx() }
        // The keyboard and the fixed tools can resize the document after focus has already arrived.
        LaunchedEffect(caret, viewportHeight, margin) {
            if (caret != null && viewportHeight > 0) {
                val space = minOf(margin, ((viewportHeight - caret.height) / 2).coerceAtLeast(0f))
                relocation.bringIntoView(Rect(caret.left, caret.top - space, caret.right, caret.bottom + space))
            }
        }
        LaunchedEffect(requestedCaret) {
            if (requestedCaret != null) {
                focus.requestFocus()
                keyboard?.show()
                onFocusHandled()
            }
        }
    } else {
        var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
        var offset by remember { mutableIntStateOf(0) }
        Text(
            text = text.ifEmpty { hint },
            color = if (text.isEmpty()) MutedStrong else Ink,
            style = style,
            modifier = field.fillMaxWidth().clickable(onClickLabel = if (isTitle) "编辑标题" else "编辑描述") {
                onOpen(offset.coerceIn(0, text.length))
            }.padding(vertical = QhSpacing.xs).pointerInput(text) {
                // Observe the tap location without taking the vertical gesture away from the sheet.
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    offset = layout?.getOffsetForPosition(down.position) ?: 0
                }
            },
            onTextLayout = { layout = it },
        )
    }
}

package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.RedSoft
import com.qinghui.tasks.ControlSurface

@Composable
internal fun QhOutlinedTextField(
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    readOnly: Boolean = false,
    label: (@Composable () -> Unit)? = null,
    placeholder: (@Composable () -> Unit)? = null,
    leadingIcon: (@Composable () -> Unit)? = null,
    trailingIcon: (@Composable () -> Unit)? = null,
    supportingText: (@Composable () -> Unit)? = null,
    isError: Boolean = false,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    singleLine: Boolean = false,
    minLines: Int = 1,
    maxLines: Int = if (singleLine) 1 else Int.MAX_VALUE,
    shape: Shape = qhStyle(QhRole.Input).shape(QhRadius.input),
    containerColor: androidx.compose.ui.graphics.Color? = null,
) {
    val style = qhStyle(QhRole.Input)
    val accent = style.accent?.emphasis ?: Blue
    val field = containerColor ?: style.accent?.soft ?: ControlSurface
    androidx.compose.material3.OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier.heightIn(min = style.space(56.dp)),
        enabled = enabled,
        readOnly = readOnly,
        textStyle = MaterialTheme.typography.bodyLarge,
        label = label,
        placeholder = placeholder,
        leadingIcon = leadingIcon,
        trailingIcon = trailingIcon,
        supportingText = supportingText,
        isError = isError,
        visualTransformation = visualTransformation,
        keyboardOptions = keyboardOptions,
        keyboardActions = keyboardActions,
        singleLine = singleLine,
        minLines = minLines,
        maxLines = maxLines,
        shape = shape,
        colors = OutlinedTextFieldDefaults.colors(
            focusedTextColor = Ink,
            unfocusedTextColor = Ink,
            disabledTextColor = Muted,
            focusedContainerColor = field,
            unfocusedContainerColor = field,
            disabledContainerColor = ControlSurface.copy(alpha = 0.72f),
            cursorColor = accent,
            focusedBorderColor = accent,
            unfocusedBorderColor = androidx.compose.ui.graphics.Color.Transparent,
            disabledBorderColor = Line.copy(alpha = 0.55f),
            errorBorderColor = HighRed,
            focusedLabelColor = qhReadableContentColor(accent, field),
            unfocusedLabelColor = MutedStrong,
            focusedPlaceholderColor = MutedStrong,
            unfocusedPlaceholderColor = MutedStrong,
            disabledLabelColor = Muted,
            errorLabelColor = HighRed,
            focusedLeadingIconColor = MutedStrong,
            unfocusedLeadingIconColor = MutedStrong,
            focusedTrailingIconColor = MutedStrong,
            unfocusedTrailingIconColor = MutedStrong,
            errorSupportingTextColor = HighRed,
            errorContainerColor = RedSoft,
        ),
    )
}

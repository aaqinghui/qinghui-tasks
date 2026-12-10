package com.qinghui.tasks.design

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import com.qinghui.tasks.Ink
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface as QinghuiSurface
import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhConfirmationUsesStack
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun QhAlertDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    title: (@Composable () -> Unit)? = null,
    text: (@Composable () -> Unit)? = null,
    properties: DialogProperties = DialogProperties(),
    form: Boolean = false,
) {
    val style = qhStyle(QhRole.Dialog)
    val container = style.accent?.soft ?: QinghuiSurface
    val shape = style.shape(QhRadius.lg)
    val topAction = form && qhLayout(QhLayout.Actions) == "top"
    val stack = !topAction && dismissButton != null && qhConfirmationUsesStack()
    val titleBlock: (@Composable () -> Unit)? = if (topAction) {
        {
            Column(verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.xs))) {
                title?.invoke()
                confirmButton()
            }
        }
    } else {
        title
    }

    QhCenteredDialog(
        onDismissRequest = onDismissRequest,
        dark = container.luminance() < 0.5f,
        dismissOnBackPress = properties.dismissOnBackPress,
        dismissOnClickOutside = properties.dismissOnClickOutside,
    ) {
        BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Surface(
                modifier = modifier
                    .fillMaxWidth(0.86f)
                    .widthIn(max = 560.dp)
                    .heightIn(max = maxHeight * 0.86f)
                    .clip(shape),
                shape = shape,
                color = container,
                contentColor = Ink,
                tonalElevation = 0.dp,
            ) {
                Column(
                    Modifier.padding(style.space(QhSpacing.lg)),
                    verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.md)),
                ) {
                    if (titleBlock != null) {
                        ProvideTextStyle(MaterialTheme.typography.headlineSmall) {
                            titleBlock()
                        }
                    }
                    if (text != null) {
                        ProvideTextStyle(MaterialTheme.typography.bodyMedium) {
                            CompositionLocalProvider(LocalContentColor provides MutedStrong) {
                                Box(
                                    Modifier.fillMaxWidth()
                                        .weight(1f, fill = false)
                                        .verticalScroll(rememberScrollState()),
                                ) {
                                    text()
                                }
                            }
                        }
                    }
                    if (!topAction) {
                        if (stack) {
                            Column(
                                Modifier.fillMaxWidth(),
                                horizontalAlignment = Alignment.End,
                                verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.xs)),
                            ) {
                                confirmButton()
                                dismissButton?.invoke()
                            }
                        } else {
                            FlowRow(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(
                                    style.space(QhSpacing.xs),
                                    Alignment.End,
                                ),
                                verticalArrangement = Arrangement.spacedBy(style.space(QhSpacing.xs)),
                            ) {
                                dismissButton?.invoke()
                                confirmButton()
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun QhInfoButton(label: String, detail: String) {
    var open by rememberSaveable { mutableStateOf(false) }
    QhIconButton({ open = true }) {
        QhIcon(QhIcons.Filled.Info, contentDescription = label, tint = MutedStrong)
    }
    if (open) QhAlertDialog(
        onDismissRequest = { open = false },
        title = { Text(label) },
        text = { Text(detail) },
        confirmButton = { QhTextButton({ open = false }) { Text("知道了") } },
    )
}

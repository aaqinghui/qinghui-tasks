// Overflow menu with two presentations selected by the appearance layout: anchored popup or
// bottom sheet. It owns the Escape/Back hierarchy (submenu → primary → closed) and restores
// focus to the trigger unless the chosen action opens another panel.
// The anchored window owns system Back; the bottom sheet is a dialog whose scrim/Back dismiss.
// Selected/value/enabled state is exposed through semantics for TalkBack.
// Harmony counterpart: harmony/entry/src/main/ets/components/QhMenu.ets.
package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.qhMenuUsesBottom
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.awaitCancellation
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.QhInputSheetWindow
import com.qinghui.tasks.Surface
import com.qinghui.tasks.interaction.QhInteractionRules

internal data class QhMenuOption(
    val label: String,
    val icon: ImageVector? = null,
    val value: String? = null,
    val selected: Boolean? = null,
    val enabled: Boolean = true,
    val opensPanel: Boolean = false,
    val modifier: Modifier = Modifier,
    val onClick: () -> Unit,
)

internal data class QhMenuSection(val options: List<QhMenuOption>, val title: String? = null)

internal data class QhMenuSubmenu(
    val label: String,
    val icon: ImageVector,
    val value: String,
    val sections: List<QhMenuSection>,
)

private enum class QhMenuLevel { Primary, Submenu }

@Composable
internal fun QhMenu(
    buttonDescription: String,
    sections: List<QhMenuSection>,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    submenu: QhMenuSubmenu? = null,
    badge: @Composable BoxScope.() -> Unit = {},
) {
    var anchor by remember { mutableStateOf(androidx.compose.ui.geometry.Rect.Zero) }
    var level by remember { mutableStateOf<QhMenuLevel?>(null) }
    var restoreButtonFocus by remember { mutableStateOf(false) }
    var returnFromSubmenu by remember { mutableStateOf(false) }
    val buttonFocus = remember { FocusRequester() }
    val firstRowFocus = remember { FocusRequester() }
    val submenuEntryFocus = remember { FocusRequester() }
    val submenuBackFocus = remember { FocusRequester() }
    val openLevel = level.takeIf { enabled }
    val menuStyle = qhStyle(QhRole.Menu)
    val iconColor = qhStyle(QhRole.Icon).accent?.emphasis ?: Ink
    val accent = qhMenuAccent(if (openLevel == null) Surface else menuStyle.accent?.soft ?: BlueSoft)
    val buttonShape = qhStyle(QhRole.Icon).shape(QhRadius.md)
    val pageDensity = LocalDensity.current
    var buttonFocused by remember { mutableStateOf(false) }
    val keyboardMode = LocalInputModeManager.current.inputMode == InputMode.Keyboard

    fun close(restoreFocus: Boolean) {
        level = null
        restoreButtonFocus = restoreFocus
    }

    // Back walks one level at a time (submenu → primary → closed); closing restores trigger focus.
    fun back() {
        if (level == QhMenuLevel.Submenu) {
            returnFromSubmenu = true
            level = QhMenuLevel.Primary
        } else {
            close(restoreFocus = true)
        }
    }

    LaunchedEffect(enabled) {
        if (!enabled) close(restoreFocus = false)
    }
    LaunchedEffect(restoreButtonFocus) {
        if (restoreButtonFocus) {
            if (enabled && keyboardMode) buttonFocus.requestFocus()
            restoreButtonFocus = false
        }
    }

    Box {
        QhIconButton(
            onClick = {
                returnFromSubmenu = false
                if (keyboardMode) buttonFocus.requestFocus()
                if (level == null) level = QhMenuLevel.Primary else close(restoreFocus = true)
            },
            modifier = modifier.onGloballyPositioned { anchor = it.boundsInWindow() }
                .focusRequester(buttonFocus)
                .focusProperties { canFocus = enabled }
                .onFocusChanged { buttonFocused = it.isFocused }
                .then(
                    when {
                        openLevel != null -> Modifier.background(menuStyle.accent?.soft ?: BlueSoft, buttonShape)
                        keyboardMode && buttonFocused -> Modifier.border(QhBorder.focus, accent, buttonShape)
                        else -> Modifier
                    },
                )
                .semantics { stateDescription = if (openLevel != null) "已展开" else "已收起" },
            enabled = enabled,
        ) {
            QhIcon(
                QhIcons.Filled.MoreVert,
                contentDescription = buttonDescription,
                tint = if (openLevel != null) accent else iconColor,
            )
        }
        badge()

        if (openLevel != null) {
            val visibleSubmenu = submenu.takeIf { openLevel == QhMenuLevel.Submenu }
            val firstOption = sections.firstNotNullOfOrNull { section -> section.options.firstOrNull { it.enabled } }
            // Start on the submenu back row, the submenu entry after returning, otherwise the
            // first enabled action; an empty menu focuses its container so Escape still works.
            val focus = when {
                visibleSubmenu != null -> submenuBackFocus
                submenu != null && (returnFromSubmenu || firstOption == null) -> submenuEntryFocus
                else -> firstRowFocus
            }
            val containerFocus = firstOption == null && submenu == null
            val scrollState = key(openLevel) { rememberScrollState() }
            val pageKeys = Modifier.onPreviewKeyEvent {
                val isBack = it.key == Key.Escape
                if (isBack && it.type == KeyEventType.KeyUp) back()
                isBack
            }.then(if (containerFocus) Modifier.focusRequester(focus).focusable() else Modifier)
            val bottom = qhMenuUsesBottom()
            val menuContent: @Composable () -> Unit = {
                CompositionLocalProvider(LocalDensity provides pageDensity) {
                    LaunchedEffect(openLevel, keyboardMode) { if (keyboardMode) focus.requestFocus() }
                    if (visibleSubmenu != null) {
                        QhMenuRow(
                            option = QhMenuOption(visibleSubmenu.label, QhIcons.AutoMirrored.Filled.ArrowBack, onClick = ::back),
                            focusRequester = submenuBackFocus,
                            accessibilityLabel = "返回上一级，${visibleSubmenu.label}",
                        )
                        QhMenuDivider()
                        QhMenuSections(visibleSubmenu.sections, onAction = ::close)
                    } else {
                        QhMenuSections(sections, firstOption, firstRowFocus, onAction = ::close)
                        if (submenu != null) {
                            if (sections.isNotEmpty()) QhMenuDivider()
                            QhMenuRow(
                                option = QhMenuOption(submenu.label, submenu.icon, submenu.value, opensPanel = true) {
                                    level = QhMenuLevel.Submenu
                                },
                                focusRequester = submenuEntryFocus,
                            )
                        }
                    }
                }
            }
            // Bottom presentation: the dialog owns system Back and the scrim dismisses the menu.
            if (bottom) {
                Dialog(
                    onDismissRequest = ::back,
                    properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
                ) {
                    val sheetDark = Surface.luminance() < 0.5f
                    QhInputSheetWindow(drawOwnScrim = true, lightStatus = !sheetDark, lightNavigation = !sheetDark)
                    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                        QhScrim(
                            alpha = QhInteractionRules.scrimAlpha("bottomMenu"),
                            onClick = { close(restoreFocus = true) },
                            onClickLabel = "关闭菜单",
                        )
                        QhSheetSurface(
                            Modifier.fillMaxWidth().heightIn(max = maxHeight * 0.86f)
                                .navigationBarsPadding().pointerInput(Unit) { awaitCancellation() }
                                .then(pageKeys).testTag("qh-menu-bottom"),
                        ) {
                            Column(Modifier.verticalScroll(scrollState).padding(horizontal = menuStyle.space(QhSpacing.xs))) {
                                menuContent()
                            }
                        }
                    }
                }
            } else {
                QhAnchoredMenuWindow(
                    anchor = anchor,
                    scrollState = scrollState,
                    onBack = ::back,
                    onOutside = { close(restoreFocus = true) },
                    modifier = pageKeys.testTag("qh-menu-anchor"),
                ) { menuContent() }
            }

        }
    }
}

@Composable
private fun QhMenuSections(
    sections: List<QhMenuSection>,
    firstOption: QhMenuOption? = null,
    firstRowFocus: FocusRequester? = null,
    onAction: (restoreFocus: Boolean) -> Unit,
) {
    sections.forEachIndexed { index, section ->
        if (index > 0) QhMenuDivider()
        section.title?.let { title ->
            Text(
                title,
                modifier = Modifier.padding(horizontal = QhSpacing.md, vertical = QhSpacing.xs)
                    .semantics { heading() },
                style = MaterialTheme.typography.labelMedium,
                color = MutedStrong,
            )
        }
        section.options.forEach { option ->
            QhMenuRow(
                option = option,
                focusRequester = firstRowFocus.takeIf { option === firstOption },
                onClick = {
                    // Actions that open another panel keep this menu hierarchy alive; plain actions
                    // close it and restore focus.
                    onAction(!option.opensPanel)
                    option.onClick()
                },
            )
        }
    }
}

@Composable
private fun QhMenuRow(
    option: QhMenuOption,
    focusRequester: FocusRequester? = null,
    accessibilityLabel: String? = null,
    onClick: () -> Unit = option.onClick,
) {
    val foreground = if (option.enabled) Ink else Ink.copy(alpha = QhOpacity.Disabled)
    val iconTint = if (option.enabled) MutedStrong else foreground
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val focused by interaction.collectIsFocusedAsState()
    val keyboardMode = LocalInputModeManager.current.inputMode == InputMode.Keyboard
    val style = qhStyle(QhRole.Menu)
    val soft = style.accent?.soft ?: BlueSoft
    val rowShape = style.shape(QhRadius.sm)
    val showCheck = option.selected == true
    val showChevron = option.opensPanel && option.value != null
    // Selected rows use the soft accent; pressed+selected composites the fill so both states stay
    // distinguishable in either theme.
    val rowBackground = when {
        pressed && showCheck -> (style.accent?.fill ?: Blue).copy(alpha = QhOpacity.Pressed).compositeOver(soft)
        pressed || showCheck -> soft
        else -> Color.Transparent
    }
    val accent = if (option.enabled) qhMenuAccent(rowBackground.compositeOver(Surface)) else foreground
    val chevron = if (LocalLayoutDirection.current == LayoutDirection.Ltr) {
        QhIcons.Filled.ChevronRight
    } else {
        QhIcons.Filled.ChevronLeft
    }
    QhDropdownMenuItem(
        modifier = option.modifier
            .heightIn(min = QhControl.minTouch)
            .then(if (focusRequester != null) Modifier.focusRequester(focusRequester) else Modifier)
            .focusProperties { canFocus = option.enabled }
            .background(rowBackground, rowShape)
            .then(
                if (keyboardMode && focused) Modifier.border(QhBorder.focus, accent, rowShape) else Modifier,
            )
            .semantics {
                role = Role.Button
                option.selected?.let { selected = it }
                if (accessibilityLabel != null) contentDescription = accessibilityLabel
            },
        enabled = option.enabled,
        onClick = onClick,
        interactionSource = interaction,
        indication = null,
        leadingIcon = option.icon?.let { icon ->
            { QhIcon(icon, contentDescription = null, modifier = Modifier.size(QhIconSize.md), tint = iconTint) }
        },
        text = {
            Text(
                option.label,
                modifier = Modifier.weight(1f),
                color = foreground,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.Medium,
            )
        },
        trailingIcon = if (showCheck || option.value != null) {
            {
                Row(
                    modifier = Modifier.widthIn(max = MenuValueMaxWidth),
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    option.value?.let {
                        Text(
                            it,
                            modifier = Modifier.weight(1f, fill = false),
                            color = accent,
                            style = MaterialTheme.typography.labelLarge,
                        )
                    }
                    if (showCheck || showChevron) {
                        QhIcon(
                            if (showCheck) QhIcons.Filled.Check else chevron,
                            contentDescription = null,
                            modifier = Modifier.size(QhIconSize.sm),
                            tint = accent,
                        )
                    }
                }
            }
        } else {
            null
        },
    )
}

@Composable
private fun qhMenuAccent(background: Color): Color {
    val brand = (qhStyle(QhRole.Menu).accent?.emphasis ?: Blue).compositeOver(background)
    val tonedBrand = lerp(brand, Ink, 0.4f)
    return qhReadableColor(brand, background, qhReadableContentColor(tonedBrand, background))
}

@Composable
private fun QhMenuDivider() {
    QhHorizontalDivider(Modifier.fillMaxWidth().padding(horizontal = QhSpacing.xs))
}

private val MenuValueMaxWidth = 104.dp

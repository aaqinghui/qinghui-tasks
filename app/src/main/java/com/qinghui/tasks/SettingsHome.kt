// Settings root shared by the drawer "设置" and the bottom-bar "我的". It only renders
// shortcuts; SettingsShellHost owns the navigation stack, so returning can focus the shortcut
// that opened the child (restoreShortcut).
// Section order follows the "settings" appearance scene; the identity row opens server settings.
// Harmony counterpart: components/QhSettingsHome.ets.
package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.design.QhControl
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSettingsSectionTitle
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTopAppBar
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.sync.SyncUiState

internal val SettingsDestination.homeLabel: String
    get() = when (this) {
        SettingsDestination.Appearance -> QhInteractionRules.settingsHomeLabel("appearance")
        SettingsDestination.MainTabs -> QhInteractionRules.settingsHomeLabel("mainTabs")
        SettingsDestination.CalendarDisplay -> QhInteractionRules.settingsHomeLabel("calendarDisplay")
        SettingsDestination.CompletedOptions -> QhInteractionRules.settingsHomeLabel("completedOptions")
        SettingsDestination.RecentlyDeletedOptions -> QhInteractionRules.settingsHomeLabel("recentlyDeletedOptions")
        SettingsDestination.SyncAndBackup -> QhInteractionRules.settingsHomeLabel("sync")
        SettingsDestination.ExternalCalendars -> QhInteractionRules.settingsHomeLabel("externalCalendars")
        SettingsDestination.About -> QhInteractionRules.settingsHomeLabel("about")
        else -> error("No settings shortcut for $this")
    }

// Groups are ordered by the "settings" appearance scene; items within a group stay fixed.
private val preferenceItems = listOf(
    SettingsDestination.Appearance to QhIcons.Filled.Palette,
    SettingsDestination.MainTabs to QhIcons.Filled.List,
    SettingsDestination.CalendarDisplay to QhIcons.Filled.CalendarMonth,
    SettingsDestination.CompletedOptions to QhIcons.Filled.TaskAlt,
    SettingsDestination.RecentlyDeletedOptions to QhIcons.Filled.DeleteOutline,
)
private val dataItems = listOf(
    SettingsDestination.SyncAndBackup to QhIcons.Filled.CloudSync,
    SettingsDestination.ExternalCalendars to QhIcons.Filled.Link,
    SettingsDestination.About to QhIcons.Filled.Info,
)

@Composable
internal fun SettingsHome(
    profile: Boolean,
    sync: SyncUiState,
    onNavigate: () -> Unit,
    onOpen: (SettingsDestination) -> Unit,
    modifier: Modifier = Modifier,
    restoreShortcut: SettingsDestination? = null,
    onFocusRestored: () -> Unit = {},
) {
    val order = qhOrder("settings", listOf("display", "account"))
    val account = sync.accountDisplayName.ifBlank { sync.accountEmail }
    val title = if (profile) "我的" else "设置"
    Column(modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas)) {
        QhTopAppBar(
            title = { Text(title, color = Ink, style = MaterialTheme.typography.headlineSmall) },
            navigationIcon = {
                QhIconButton(onClick = onNavigate) {
                    QhIcon(
                        if (profile) QhIcons.Filled.Menu else QhIcons.AutoMirrored.Filled.ArrowBack,
                        if (profile) "打开清单导航" else "返回",
                    )
                }
            },
        )
        LazyColumn(
            modifier = Modifier.weight(1f).then(if (profile) Modifier else Modifier.navigationBarsPadding())
                .testTag("settings-list"),
            contentPadding = PaddingValues(start = QhSpacing.md, end = QhSpacing.md, bottom = QhSpacing.lg),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        ) {
            item("identity") {
                Row(
                    modifier = Modifier.fillMaxWidth().clip(qhStyle(QhRole.Row).shape(QhRadius.md))
                        .clickable(role = Role.Button) { onOpen(SettingsDestination.HttpServer) }
                        .padding(horizontal = QhSpacing.xs, vertical = QhSpacing.md),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
                ) {
                    Box(Modifier.size(QhControl.minTouch).background(BlueSoft, CircleShape), contentAlignment = Alignment.Center) {
                        QhIcon(QhIcons.Outlined.Person, null, tint = Blue)
                    }
                    Column(Modifier.weight(1f)) {
                        Text(account.ifBlank { "本机工作区" }, style = MaterialTheme.typography.titleLarge, color = Ink)
                        if (account.isNotBlank() && sync.workspaceName.isNotBlank()) {
                            Text(sync.workspaceName, style = MaterialTheme.typography.bodyMedium, color = MutedStrong)
                        }
                    }
                    QhIcon(QhIcons.Filled.ChevronRight, "账号设置", tint = MutedStrong)
                }
            }
            for (group in order) item(group) {
                val preferences = group == "display"
                QhSettingsSectionTitle(QhInteractionRules.settingsHomeSectionTitle(group))
                SettingsShortcutGrid(if (preferences) preferenceItems else dataItems, onOpen, restoreShortcut, onFocusRestored)
            }
        }
    }
}

@Composable
private fun SettingsShortcutGrid(
    items: List<Pair<SettingsDestination, ImageVector>>,
    onOpen: (SettingsDestination) -> Unit,
    restoreShortcut: SettingsDestination?,
    onFocusRestored: () -> Unit,
) {
    val rowStyle = qhStyle(QhRole.Row)
    QhSettingsSurface {
        Column(Modifier.fillMaxWidth().padding(QhSpacing.xs)) {
            // Column count comes from the shared rule so the grid matches Harmony at the same width.
            val columns = QhInteractionRules.settingsShortcutGridColumns(items.size)
            for (line in items.chunked(columns)) {
                Row(Modifier.fillMaxWidth()) {
                    for ((destination, icon) in line) {
                        val focus = remember(destination) { FocusRequester() }
                        // Returning from a shortcut restores focus to the same tile for keyboard
                        // and TalkBack users.
                        if (restoreShortcut == destination) LaunchedEffect(destination) {
                            focus.requestFocus()
                            onFocusRestored()
                        }
                        Column(
                            Modifier.weight(1f).heightIn(min = QhControl.minTouch)
                                .clip(rowStyle.shape(QhRadius.sm)).focusRequester(focus).clickable(role = Role.Button) { onOpen(destination) }
                                .padding(horizontal = QhSpacing.xxs, vertical = rowStyle.space(QhSpacing.sm)),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            QhIcon(icon, null, tint = rowStyle.accent?.emphasis ?: Ink, modifier = Modifier.size(22.dp))
                            Text(destination.homeLabel, textAlign = TextAlign.Center, color = Ink,
                                style = MaterialTheme.typography.labelLarge)
                        }
                    }
                    repeat(columns - line.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

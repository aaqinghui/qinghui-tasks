package com.qinghui.tasks.appearance

import android.content.ClipData
import android.content.ClipboardManager
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.platform.LocalDensity
import com.qinghui.tasks.blockPlanningPageBackground
import com.qinghui.tasks.brandSwatch
import com.qinghui.tasks.design.QhChipVariant
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.text.KeyboardOptions
import com.qinghui.tasks.DisplayChange
import com.qinghui.tasks.AppSettings
import com.qinghui.tasks.AppTextSize
import com.qinghui.tasks.Canvas
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.ThemeMode
import com.qinghui.tasks.ThemePalette
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhSettingsActionRow
import com.qinghui.tasks.design.QhSettingsSectionTitle
import com.qinghui.tasks.design.QhSettingsSurface
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSwitch
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar
import com.qinghui.tasks.interaction.QhInteractionRules
import kotlinx.coroutines.launch
import java.io.IOException

internal fun presetLabel(preset: String): String = when (preset) {
    "calm" -> "清爽分组"
    "compact" -> "紧凑布局"
    else -> preset
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun AppearanceSettingsScreen(
    settings: AppSettings,
    onBack: () -> Unit,
    applyAppearance: suspend (AppearanceConfig, AppTextSize, Boolean) -> Unit,
    saveDisplay: (DisplayChange, () -> Unit) -> Unit,
) {
    val context = LocalContext.current
    val catalog = remember(context) { AppearanceCatalog.get(context) }
    val codec = remember(catalog) { AppearanceCodec(catalog) }
    val draftSaver = remember(codec) {
        Saver<AppearanceConfig, String>(save = { codec.write(it) }, restore = codec::read)
    }
    val applied = settings.appearance
    var draft by rememberSaveable(stateSaver = draftSaver) { mutableStateOf(applied) }
    var useImportedBrand by rememberSaveable { mutableStateOf(false) }
    var page by rememberSaveable { mutableStateOf<String?>(null) }
    var role by rememberSaveable { mutableStateOf<String?>(null) }
    var previewScene by rememberSaveable { mutableStateOf("editor") }
    var advancedExpanded by rememberSaveable { mutableStateOf(false) }
    var rulesExpanded by rememberSaveable { mutableStateOf(false) }
    var preview by rememberSaveable { mutableStateOf(false) }
    var rulesText by rememberSaveable { mutableStateOf("") }
    var rulesTooLarge by rememberSaveable { mutableStateOf(false) }
    var message by rememberSaveable { mutableStateOf("") }
    var error by rememberSaveable { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current

    fun feedback(text: String, failed: Boolean = false) {
        message = text
        error = failed
    }

    fun changeDisplay(change: DisplayChange) {
        message = ""
        if (change.mode != null) draft = draft.copy(mode = change.mode)
        if (change.brand != null) draft = draft.copy(brand = change.brand)
        if (change.dynamicColor != null) useImportedBrand = false
        saveDisplay(change) { feedback("未能保存外观，请重试。", true) }
    }

    fun export() {
        rulesText = codec.write(draft)
        rulesTooLarge = false
        feedback("已生成草稿规则，可以复制。")
    }

    fun import() {
        try {
            val imported = codec.read(rulesText)
            draft = imported
            useImportedBrand = imported.brand != null
            focus.clearFocus()
            feedback("规则已载入草稿。")
        } catch (invalid: AppearanceFormatException) {
            feedback(invalid.message.orEmpty(), true)
        }
    }

    fun apply() {
        if (saving) return
        focus.clearFocus()
        saving = true
        scope.launch {
            try {
                applyAppearance(draft, settings.textSize, settings.dynamicColor && !useImportedBrand)
                useImportedBrand = false
                feedback("外观已应用。")
            } catch (_: IOException) {
                feedback("未能保存外观，请重试。", true)
            } finally {
                saving = false
            }
        }
    }

    BackHandler(enabled = saving) {}
    val actionsAtTop = qhLayout(QhLayout.Actions) == "top"
    val groups = qhOrder("appearance", listOf("group1", "group2", "group3"))
    val hasChanges = draft != applied || (useImportedBrand && settings.dynamicColor)
    val showRuleActions = advancedExpanded || rulesExpanded
    val actions: @Composable () -> Unit = {
        Surface(color = com.qinghui.tasks.Surface) {
            FlowRow(
                modifier = Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md, vertical = QhSpacing.xxs),
                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs, Alignment.End),
            ) {
                QhTextButton(onClick = { preview = true }, enabled = !saving) {
                    Text("预览草稿")
                }
                QhButton(onClick = ::apply, enabled = hasChanges, loading = saving) { Text("应用") }
            }
        }
    }
    Scaffold(
        modifier = Modifier.fillMaxSize().blockPlanningPageBackground().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)),
        containerColor = Canvas,
        topBar = {
            Column {
                QhTopAppBar(
                    title = {
                        Text(
                            QhInteractionRules.settingsHomeLabel("appearance"),
                            fontWeight = FontWeight.Bold,
                        )
                    },
                    actions = {
                        if (showRuleActions && actionsAtTop) QhTextButton(onClick = ::apply, enabled = hasChanges && !saving) { Text("应用") }
                    },
                    navigationIcon = {
                        QhIconButton(onClick = onBack, enabled = !saving) {
                            QhIcon(QhIcons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                        }
                    },
                )

            }
        },
        bottomBar = {
            Column(Modifier.navigationBarsPadding().imePadding()) {
                if (message.isNotEmpty()) Text(
                    message,
                    Modifier.padding(horizontal = QhSpacing.md, vertical = QhSpacing.xxs).testTag("appearance-feedback"),
                    color = if (error) HighRed else MutedStrong,
                    style = MaterialTheme.typography.bodyMedium,
                )
                if (showRuleActions && !actionsAtTop) actions() else if (showRuleActions) QhTextButton(
                    onClick = { preview = true }, enabled = !saving, modifier = Modifier.fillMaxWidth(),
                ) { Text("预览草稿") }
            }
        },
    ) { padding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(padding).testTag("appearance-list"),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(QhSpacing.md),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            for (group in groups.filterNot { it == "group1" }) {
                item(group) {
                    when (group) {
                        "group2" -> {
                            QhSettingsSectionTitle("显示")
                            QhSettingsSurface {
                                Column(Modifier.padding(QhSpacing.sm), verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                                    Text("显示模式", style = MaterialTheme.typography.titleSmall)
                                    AppearanceChoices(ThemeMode.entries, settings.themeMode, ThemeMode::title) {
                                        changeDisplay(DisplayChange(mode = it))
                                    }
                                    Text("字体大小", style = MaterialTheme.typography.titleSmall)
                                    AppearanceChoices(AppTextSize.entries, settings.textSize, AppTextSize::title) { changeDisplay(DisplayChange(textSize = it)) }
                                    Text("品牌配色", style = MaterialTheme.typography.titleSmall)
                                    AppearanceChoices(
                                        ThemePalette.entries, settings.themePalette.takeUnless { settings.dynamicColor }, ThemePalette::title,
                                        maxColumns = 2,
                                        leading = { palette ->
                                            Box(Modifier.size(QhSpacing.lg).background(palette.brandSwatch, CircleShape))
                                        },
                                    ) {
                                        changeDisplay(DisplayChange(brand = it, dynamicColor = false))
                                    }
                                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                        Text("动态取色", Modifier.weight(1f))
                                        QhSwitch(
                                            checked = settings.dynamicColor,
                                            enabled = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S,
                                            onCheckedChange = { changeDisplay(DisplayChange(dynamicColor = it)) },
                                        )
                                    }
                                }
                            }
                        }
                        "group3" -> {
                            QhSettingsSectionTitle("自定义")
                            QhSettingsSurface {
                                QhSettingsActionRow(QhIcons.Filled.SettingsSuggest, "页面与控件",
                                    if (advancedExpanded) "收起" else "") { advancedExpanded = !advancedExpanded }
                            }
                            if (advancedExpanded) {
                                AppearanceRuleEditor(
                                    catalog, draft, page, role, { page = it }, { role = it }, { draft = it },
                                )
                                QhTextButton(onClick = {
                                    draft = AppearanceConfig(preset = catalog.defaultPreset, mode = draft.mode, brand = draft.brand)
                                    feedback("布局已恢复默认，请应用草稿。")
                                }) { Text("恢复布局默认") }
                            }
                        }
                    }
                }
            }
            item("rules") {
                QhSettingsSurface {
                    QhSettingsActionRow(QhIcons.Filled.Palette, "主题规则",
                        if (rulesExpanded) "收起" else "导入或导出") { rulesExpanded = !rulesExpanded }
                }
            }
            if (rulesExpanded) item("rules-editor") {
                QhSettingsSurface {
                    Column(Modifier.padding(QhSpacing.sm), verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                        QhOutlinedTextField(
                            value = rulesText,
                            onValueChange = {
                                rulesTooLarge = it.length > AppearanceMaxBytes || it.toByteArray().size > AppearanceMaxBytes
                                if (rulesTooLarge) {
                                    feedback("主题文本超过 64 KiB。", true)
                                } else {
                                    rulesText = it
                                }
                            },
                            label = { Text("主题 JSON 或 v1 变量") },
                            modifier = Modifier.fillMaxWidth().testTag("appearance-rules"),
                            minLines = 3,
                            maxLines = 7,
                        )
                        if (draft.mode != null || draft.brand != null) {
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
                                if (draft.mode != null) QhTextButton(onClick = { draft = draft.copy(mode = null) }) {
                                    Text("规则沿用本机模式")
                                }
                                if (draft.brand != null) QhTextButton(onClick = { draft = draft.copy(brand = null); useImportedBrand = false }) {
                                    Text("规则沿用本机配色")
                                }
                            }
                        }
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
                            QhTextButton(onClick = ::import, enabled = !rulesTooLarge) { Text("导入到草稿") }
                            QhTextButton(onClick = ::export) { Text("导出草稿") }
                            QhTextButton(onClick = {
                                val clipboard = context.getSystemService(ClipboardManager::class.java)
                                clipboard.setPrimaryClip(ClipData.newPlainText("清辉外观", codec.write(draft)))
                                feedback("已复制草稿规则。")
                            }) { Text("复制规则") }
                        }
                    }
                }
            }
        }
    }
    if (preview) AppearanceDraftPreview(
        draft, settings.themeMode, settings.themePalette, settings.textSize, settings.dynamicColor && !useImportedBrand,
        previewScene, { previewScene = it },
    ) { preview = false }
}

@Composable
private fun <T> AppearanceChoices(
    values: List<T>,
    selected: T?,
    label: (T) -> String,
    maxColumns: Int = 3,
    leading: (@Composable (T) -> Unit)? = null,
    onChoice: (T) -> Unit,
) {
    val fontScale = LocalDensity.current.fontScale.coerceAtLeast(1f)
    BoxWithConstraints(Modifier.fillMaxWidth().selectableGroup()) {
        val columns = (maxWidth / (88.dp * fontScale)).toInt().coerceIn(1, maxColumns)
        Column {
            for (line in values.chunked(columns)) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
                for (value in line) QhChip(
                    label(value), selected = value == selected, onClick = { onChoice(value) },
                    modifier = Modifier.weight(1f), variant = QhChipVariant.SingleChoice,
                    leading = leading?.let { icon -> { icon(value) } }, allowWrap = true,
                )
                repeat(columns - line.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
internal fun <T> AppearancePick(
    title: String,
    current: String,
    choices: Map<T, String>,
    onSelect: (T) -> Unit,
) {
    var show by rememberSaveable { mutableStateOf(false) }
    QhSettingsActionRow(QhIcons.Filled.SettingsSuggest, title, current) { show = true }
    if (show) {
        QhAlertDialog(
            onDismissRequest = { show = false },
            title = { Text(title) },
            confirmButton = { QhTextButton(onClick = { show = false }) { Text("返回") } },
            text = {
                Column(Modifier.heightIn(max = 384.dp).verticalScroll(rememberScrollState())) {
                    choices.forEach { (value, label) ->
                        QhTextButton(
                            onClick = {
                                onSelect(value)
                                show = false
                            },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterStart) {
                                Text(label, fontWeight = if (label == current) FontWeight.Bold else FontWeight.Normal)
                            }
                        }
                    }
                }
            },
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AppearanceRuleEditor(
    catalog: AppearanceCatalog,
    config: AppearanceConfig,
    page: String?,
    role: String?,
    onPage: (String?) -> Unit,
    onRole: (String?) -> Unit,
    update: (AppearanceConfig) -> Unit,
) {
    val layer = config.layer(page)
    val explicitStyle = layer.styleFor(role)
    val effectiveStyle = config.style(page, role)
    val layouts = config.layout(catalog, page)
    var layoutKey by rememberSaveable { mutableStateOf(catalog.layouts.keys.first()) }
    var sceneKey by rememberSaveable(page) { mutableStateOf<String?>(null) }
    val orderable = catalog.scenes.filterValues { it.page == page && it.slots.size > 1 }
    val scene = sceneKey ?: orderable.keys.firstOrNull()

    fun editStyle(edit: (AppearanceStyle) -> AppearanceStyle) =
        update(config.editLayer(page) { it.editStyle(role, edit) })

    QhSettingsSurface {
        Column(Modifier.padding(QhSpacing.xs), verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
            AppearancePick("作用范围", catalog.pages[page] ?: "全局", linkedMapOf<String?, String>(null to "全局") + catalog.pages, onPage)
            AppearancePick("控件类型", catalog.roles[role] ?: "所有控件", linkedMapOf<String?, String>(null to "所有控件") + catalog.roles, onRole)
            AppearancePick(
                "圆角", explicitStyle.radius?.toString() ?: "继承",
                linkedMapOf<Int?, String>(null to "继承") + (0..32).associateWith(Int::toString),
            ) { value -> editStyle { it.copy(radius = value) } }
            AppearancePick(
                "间距", explicitStyle.rhythm?.label ?: "继承",
                linkedMapOf<AppearanceRhythm?, String>(null to "继承") + AppearanceRhythm.entries.associateWith { it.label },
            ) { value -> editStyle { it.copy(rhythm = value) } }
            AccentEditor(explicitStyle.accent, effectiveStyle.accent) { value -> editStyle { it.copy(accent = value) } }
            AppearancePick("布局项目", catalog.layouts.getValue(layoutKey).label, catalog.layouts.mapValues { it.value.label }) {
                layoutKey = it
            }
            val layout = catalog.layouts.getValue(layoutKey)
            val selection = layer.layout[layoutKey]
            AppearancePick(
                layout.label,
                layout.choices[selection] ?: "继承 · ${layout.choices.getValue(layouts.getValue(layoutKey))}",
                linkedMapOf<String?, String>(null to "继承") + layout.choices,
            ) { value ->
                update(config.editLayer(page) {
                    it.copy(layout = if (value == null) it.layout - layoutKey else it.layout + (layoutKey to value))
                })
            }
            if (scene != null) {
                val definition = orderable.getValue(scene)
                val order = config.order(catalog, scene)
                AppearancePick("区块所属场景", definition.label, orderable.mapValues { it.value.label }) { sceneKey = it }
                order.forEachIndexed { index, slot ->
                    val label = definition.slots.getValue(slot)
                    Row(Modifier.fillMaxWidth().padding(start = QhSpacing.xs), verticalAlignment = Alignment.CenterVertically) {
                        Text(label, Modifier.weight(1f))
                        QhIconButton(
                            onClick = {
                                update(config.editLayer(page) {
                                    it.copy(orders = it.orders + (scene to order.move(index, index - 1)))
                                })
                            },
                            enabled = index > 0,
                        ) { QhIcon(QhIcons.Filled.ArrowUpward, "上移$label") }
                        QhIconButton(
                            onClick = {
                                update(config.editLayer(page) {
                                    it.copy(orders = it.orders + (scene to order.move(index, index + 1)))
                                })
                            },
                            enabled = index < order.lastIndex,
                        ) { QhIcon(QhIcons.Filled.ArrowDownward, "下移$label") }
                    }
                }
                QhTextButton(
                    onClick = { update(config.editLayer(page) { it.copy(orders = it.orders - scene) }) },
                    enabled = scene in layer.orders,
                ) { Text("恢复区块继承") }
            }
        }
    }
}

private fun List<String>.move(from: Int, to: Int): List<String> = toMutableList().apply {
    add(to, removeAt(from))
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AccentEditor(explicit: String?, effective: String?, onAccent: (String?) -> Unit) {
    var show by rememberSaveable { mutableStateOf(false) }
    QhSettingsActionRow(
        QhIcons.Filled.Palette, "强调色", explicit ?: if (effective == null) "继承" else "继承 · $effective",
    ) { show = true }
    if (show) {
        var text by rememberSaveable { mutableStateOf(explicit.orEmpty()) }
        var error by rememberSaveable { mutableStateOf(false) }
        QhAlertDialog(
            onDismissRequest = { show = false },
            title = { Text("强调色") },
            text = {
                QhOutlinedTextField(
                    value = text,
                    onValueChange = { text = it.take(7); error = false },
                    label = { Text("#RRGGBB") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Ascii),
                    singleLine = true,
                    isError = error,
                    supportingText = if (error) ({ Text("请输入六位色值") }) else null,
                )
            },
            confirmButton = {
                QhButton(onClick = {
                    try {
                        onAccent(normalizeAppearanceAccent(text))
                        show = false
                    } catch (_: AppearanceFormatException) {
                        error = true
                    }
                }) { Text("设为例外") }
            },
            dismissButton = {
                QhTextButton(onClick = { onAccent(null); show = false }) { Text("恢复继承") }
            },
        )
    }
}

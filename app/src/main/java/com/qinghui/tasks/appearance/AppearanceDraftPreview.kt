package com.qinghui.tasks.appearance

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.AppTextSize
import com.qinghui.tasks.Canvas
import com.qinghui.tasks.QinghuiTheme
import com.qinghui.tasks.SettingsSectionTitle
import com.qinghui.tasks.SettingsSurface
import com.qinghui.tasks.ThemeMode
import com.qinghui.tasks.ThemePalette
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhCheckbox
import com.qinghui.tasks.design.QhHorizontalDivider
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTopAppBar

@Composable
internal fun AppearanceDraftPreview(
    draft: AppearanceConfig,
    deviceMode: ThemeMode,
    deviceBrand: ThemePalette,
    textSize: AppTextSize,
    dynamicColor: Boolean,
    scene: String,
    onScene: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val catalog = remember(context) { AppearanceCatalog.get(context) }
    val definition = catalog.scenes.getValue(scene)
    QinghuiTheme(
        themeMode = draft.mode ?: deviceMode,
        palette = draft.brand ?: deviceBrand,
        textSize = textSize,
        dynamicColor = dynamicColor,
        appearance = draft,
        preview = true,
    ) {
        QhAppearanceScene(scene) {
            QhAlertDialog(
                onDismissRequest = onDismiss,
                title = { Text("草稿预览 · ${presetLabel(draft.preset)}") },
                confirmButton = { QhButton(onClick = onDismiss) { Text("返回编辑外观") } },
                text = {
                    Column(
                        Modifier.heightIn(max = 480.dp).verticalScroll(rememberScrollState()).testTag("appearance-preview"),
                        verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                    ) {
                        AppearancePick("预览场景", definition.label, catalog.scenes.mapValues { it.value.label }, onScene)
                        DraftSpecimen(scene, definition)
                    }
                },
            )
        }
    }
}

@Composable
private fun DraftSpecimen(scene: String, definition: AppearanceScene) {
    var checked by remember { mutableStateOf(false) }
    val ordered = qhOrder(scene)
    val topAction = qhLayout(QhLayout.Actions) == "top"
    val action: @Composable () -> Unit = {
        QhButton(onClick = { checked = !checked }) { Text(if (scene == "editor") "保存任务" else "应用") }
    }
    Column(Modifier.background(Canvas)) {
        QhTopAppBar(
            title = { Text(definition.label, style = MaterialTheme.typography.titleSmall) },
            includeStatusBarInset = false,
        )
        if (topAction) action()
        Column(Modifier.fillMaxWidth().padding(QhSpacing.xs)) {
            if (scene == "editor" || scene == "search" || scene == "quick" || scene == "controls") {
                QhOutlinedTextField(
                    "整理周会提纲", {}, Modifier.fillMaxWidth(), readOnly = true, singleLine = true,
                    label = { Text(if (scene == "search") "搜索任务" else "任务标题") },
                )
            }
            SettingsSurface {
                Column(Modifier.padding(QhSpacing.xs)) {
                    if (ordered.isEmpty()) QhCheckbox(checked, { checked = it })
                    ordered.forEachIndexed { index, key ->
                        if (index > 0) QhHorizontalDivider()
                        SettingsSectionTitle(definition.slots.getValue(key))
                        when (key) {
                            "checklist" -> QhCheckbox(checked, { checked = it })
                            "schedule" -> Text("今天 09:30 · 提前 10 分钟")
                            "tags" -> Text("工作")
                        }
                    }
                }
            }
        }
        if (!topAction) action()
    }
}

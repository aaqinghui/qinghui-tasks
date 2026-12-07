package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.ControlSurface
import com.qinghui.tasks.Canvas
import com.qinghui.tasks.Green
import com.qinghui.tasks.HighRed
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.sync.FirstLoginMergePrompt
import com.qinghui.tasks.sync.OfflineAccountAction
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

private data class AccountAuthSubmission(
    val url: String,
    val register: Boolean,
    val displayName: String,
    val email: String,
    val password: String,
    val autoSync: Boolean,
)

@Composable
internal fun QhFirstLoginMergeDialog(
    prompt: FirstLoginMergePrompt,
    applying: Boolean,
    onMerge: () -> Unit,
    onUseRemote: () -> Unit,
    onCancel: () -> Unit,
) {
    QhAlertDialog(
        onDismissRequest = { if (!applying) onCancel() },
        title = { Text("本机任务如何处理？") },
        confirmButton = {
            QhButton(
                enabled = !applying,
                onClick = onMerge,
            ) {
                Text(if (applying) "处理中…" else "合并到账号")
            }
        },
        dismissButton = {
            QhTextButton(enabled = !applying, onClick = onUseRemote) {
                Text("仅使用云端", color = HighRed)
            }
        },
    )
}

@Composable
internal fun QhSyncConflictDialog(
    tasks: List<Task>,
    onDismiss: () -> Unit,
    onResolve: (Task, Boolean) -> Unit,
) = QhAppearanceScene("conflict") {
    val order = qhOrder("conflict", listOf("device", "cloud"))
    QhAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("同步冲突（${tasks.size}）") },
        text = {
            if (tasks.isEmpty()) {
                Text("没有待处理冲突。", color = Muted)
            } else {
                Column(
                    modifier = Modifier.fillMaxWidth().heightIn(max = 420.dp)
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    tasks.forEach { task ->
                        val isHttpConflict = task.hasHttpSyncConflict
                        val remoteDeleted = if (isHttpConflict) {
                            task.httpConflictRemoteDeleted
                        } else {
                            task.conflictRemoteDeleted
                        }
                        val remoteJson = if (isHttpConflict) {
                            task.httpConflictRemoteJson
                        } else {
                            task.conflictRemoteJson
                        }
                        val remoteLabel = if (isHttpConflict) "服务器" else "思源"
                        val remoteTitle = if (remoteDeleted) {
                            "$remoteLabel 已删除这项任务"
                        } else {
                            runCatching {
                                JSONObject(remoteJson).optString("title", "$remoteLabel 版本")
                            }.getOrDefault("$remoteLabel 版本")
                        }
                        Column(
                            modifier = Modifier.fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(Canvas)
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Text(task.title, color = Ink, fontWeight = FontWeight.SemiBold)
                            for (slot in order) {
                                if (slot == "device") {
                                    Text(
                                        if (task.deleted) "手机：准备删除" else "手机：${task.title}",
                                        color = Muted, fontSize = 12.sp,
                                    )
                                } else Text("$remoteLabel：$remoteTitle", color = Muted, fontSize = 12.sp)
                            }
                            Row(
                                Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.End,
                            ) {
                                QhTextButton(onClick = { onResolve(task, false) }) {
                                    Text(if (task.deleted) "保留手机删除" else "保留手机版")
                                }
                                QhTextButton(onClick = { onResolve(task, true) }) {
                                    Text(if (remoteDeleted) "采用远端删除" else "采用远端版")
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = { QhTextButton(onClick = onDismiss) { Text("完成") } },
    )
}

@Composable
internal fun QhSyncServerSettings(
    initialUrl: String,
    accountEmail: String,
    accountDisplayName: String,
    workspaceName: String,
    loggedIn: Boolean,
    initialAutoSync: Boolean,
    syncStatus: String,
    syncing: Boolean,
    syncingMessage: String,
    firstLoginMergePrompt: FirstLoginMergePrompt?,
    offlineAccountAction: OfflineAccountAction? = null,
    onResolveFirstLoginMerge: (Boolean) -> Unit,
    onCancelFirstLoginMerge: () -> Unit,
    onConfirmOfflineAccountAction: () -> Unit = {},
    onCancelOfflineAccountAction: () -> Unit = {},
    onDismiss: () -> Unit,
    onAuthenticate: (String, Boolean, String, String, String, Boolean) -> Unit,
    onLogout: () -> Unit,
) = QhAppearanceScene("account") {
    var url by rememberSaveable { mutableStateOf(initialUrl) }
    var email by rememberSaveable { mutableStateOf(accountEmail) }
    var displayName by rememberSaveable { mutableStateOf(accountDisplayName) }
    var password by remember { mutableStateOf("") }
    var showPassword by rememberSaveable { mutableStateOf(false) }
    var register by rememberSaveable { mutableStateOf(false) }
    var showForm by rememberSaveable { mutableStateOf(!loggedIn) }
    var autoSync by rememberSaveable { mutableStateOf(initialAutoSync) }
    var logoutConfirmOpen by rememberSaveable { mutableStateOf(false) }
    var switchConfirmOpen by remember { mutableStateOf(false) }
    var pendingSwitch by remember { mutableStateOf<AccountAuthSubmission?>(null) }
    val validForm = url.trim().let { it.startsWith("https://") || it.startsWith("http://") } &&
        email.contains("@") && password.length >= 8 &&
        (!register || displayName.isNotBlank())
    val order = qhOrder("account", listOf("account", "server", "sessions"))
    if (firstLoginMergePrompt != null) {
        QhFirstLoginMergeDialog(
            prompt = firstLoginMergePrompt,
            applying = syncing,
            onMerge = { onResolveFirstLoginMerge(true) },
            onUseRemote = { onResolveFirstLoginMerge(false) },
            onCancel = onCancelFirstLoginMerge,
        )
    } else if (offlineAccountAction != null) {
        QhConfirmDialog(
            title = if (offlineAccountAction == OfflineAccountAction.Logout) {
                QhInteractionRules.accountOfflineLogoutTitle
            } else {
                QhInteractionRules.accountOfflineSwitchTitle
            },
            message = if (offlineAccountAction == OfflineAccountAction.Logout) {
                QhInteractionRules.accountOfflineWarning("退出")
            } else {
                QhInteractionRules.accountOfflineWarning("切换")
            },
            confirmLabel = if (offlineAccountAction == OfflineAccountAction.Logout) {
                QhInteractionRules.accountOfflineLogoutAction
            } else {
                QhInteractionRules.accountOfflineSwitchAction
            },
            onConfirm = onConfirmOfflineAccountAction,
            onDismiss = onCancelOfflineAccountAction,
            destructive = true,
        )
    } else if (switchConfirmOpen) {
        QhConfirmDialog(
            title = QhInteractionRules.accountSwitchConfirmTitle,
            message = QhInteractionRules.accountSwitchConfirmBody,
            confirmLabel = QhInteractionRules.accountSwitchConfirmAction,
            onConfirm = {
                pendingSwitch?.let { submission ->
                    switchConfirmOpen = false
                    pendingSwitch = null
                    onAuthenticate(
                        submission.url,
                        submission.register,
                        submission.displayName,
                        submission.email,
                        submission.password,
                        submission.autoSync,
                    )
                }
            },
            onDismiss = {
                switchConfirmOpen = false
                pendingSwitch = null
            },
            destructive = true,
        )
    } else if (logoutConfirmOpen) {
        QhConfirmDialog(
            title = QhInteractionRules.accountLogoutConfirmTitle,
            message = QhInteractionRules.accountLogoutConfirmBody,
            confirmLabel = QhInteractionRules.accountLogoutConfirmAction,
            onConfirm = {
                logoutConfirmOpen = false
                onLogout()
            },
            onDismiss = { logoutConfirmOpen = false },
            destructive = true,
        )
    } else QhAlertDialog(
        onDismissRequest = onDismiss,
        form = true,
        title = { Text("清辉服务器", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 500.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                for (slot in order) {
                    when (slot) {
                        "account" -> {
                            if (loggedIn && !showForm) {
                                Surface(color = ControlSurface, shape = RoundedCornerShape(14.dp)) {
                                    Column(Modifier.fillMaxWidth().padding(14.dp)) {
                                        Text(
                                            accountDisplayName.ifBlank { accountEmail },
                                            color = Ink,
                                            fontWeight = FontWeight.SemiBold,
                                        )
                                        Text(accountEmail, color = Muted, fontSize = 12.sp)
                                        if (workspaceName.isNotBlank()) {
                                            Text("工作区：$workspaceName", color = Muted, fontSize = 12.sp)
                                        }
                                    }
                                }
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.Start,
                                ) {
                                    QhTextButton(
                                        enabled = !syncing,
                                        onClick = { showForm = true },
                                    ) { Text(QhInteractionRules.accountSwitchEntry) }
                                    QhTextButton(
                                        enabled = !syncing,
                                        onClick = { logoutConfirmOpen = true },
                                    ) { Text(QhInteractionRules.accountLogoutEntry, color = HighRed) }
                                }
                            } else {
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    QhFilterChip(
                                        selected = !register,
                                        onClick = { register = false },
                                        label = { Text("登录") },
                                    )
                                    QhFilterChip(
                                        selected = register,
                                        onClick = { register = true },
                                        label = { Text("注册") },
                                    )
                                }
                                if (register) {
                                    QhOutlinedTextField(
                                        value = displayName,
                                        onValueChange = { displayName = it.take(120) },
                                        label = { Text("显示名称") },
                                        singleLine = true,
                                        modifier = Modifier.fillMaxWidth().testTag("qh-sync-display-name"),
                                    )
                                }
                                QhOutlinedTextField(
                                    value = email,
                                    onValueChange = { email = it.trim() },
                                    label = { Text("邮箱") },
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth().testTag("qh-sync-email"),
                                )
                                QhOutlinedTextField(
                                    value = password,
                                    onValueChange = { password = it },
                                    label = { Text("密码") },
                                    supportingText = { Text("至少 8 个字符") },
                                    trailingIcon = {
                                        SecretVisibilityButton(showPassword) { showPassword = !showPassword }
                                    },
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth().testTag("qh-sync-password"),
                                    visualTransformation = secretTransformation(showPassword),
                                )
                                if (loggedIn) {
                                    QhTextButton(
                                        enabled = !syncing,
                                        onClick = { showForm = false },
                                    ) { Text("取消切换") }
                                }
                            }
                        }
                        "server" -> if (!loggedIn || showForm) {
                            QhOutlinedTextField(
                                value = url,
                                onValueChange = { url = it },
                                label = { Text("服务器地址") },
                                placeholder = { Text("https://tasks.example.com") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth().testTag("qh-sync-url"),
                            )
                        } else {
                            Text("服务器", color = Ink, fontWeight = FontWeight.Medium)
                            Text(runCatching { java.net.URI(url).host }.getOrNull().orEmpty(), color = Muted)
                        }
                        "sessions" -> {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Text("自动同步", color = Ink, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                                    Text("启动、任务变更和后台联网时同步", color = Muted, fontSize = 11.sp)
                                }
                                QhSwitch(checked = autoSync, onCheckedChange = { autoSync = it })
                            }
                            SyncStatusLine(
                                syncing = syncing,
                                syncingMessage = syncingMessage,
                                syncStatus = syncStatus,
                                errorPrefixes = listOf(
                                    "服务器连接失败",
                                    "同步失败",
                                    "登录失败",
                                    "注册失败",
                                ),
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            if (!loggedIn || showForm) {
                QhButton(
                    enabled = validForm && !syncing,
                    onClick = {
                        val submission = AccountAuthSubmission(
                            url = url,
                            register = register,
                            displayName = displayName,
                            email = email,
                            password = password,
                            autoSync = autoSync,
                        )
                        if (accountEmail.isNotBlank() &&
                            QhInteractionRules.accountIdentityChanges(accountEmail, initialUrl, email, url)
                        ) {
                            pendingSwitch = submission
                            switchConfirmOpen = true
                        } else {
                            onAuthenticate(
                                submission.url,
                                submission.register,
                                submission.displayName,
                                submission.email,
                                submission.password,
                                submission.autoSync,
                            )
                        }
                    },
                ) {
                    Text(
                        when {
                            syncing -> if (register) "注册中…" else "登录中…"
                            register -> "注册并同步"
                            else -> "登录并同步"
                        },
                    )
                }
            } else {
                QhButton(
                    enabled = !syncing,
                    onClick = onDismiss,
                ) { Text("完成") }
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
internal fun QhSyncSettings(
    initialUrl: String,
    tokenAlreadySaved: Boolean,
    initialAutoSync: Boolean,
    httpConfigured: Boolean,
    httpAutoSync: Boolean,
    lastSyncAt: Long,
    syncStatus: String,
    syncing: Boolean,
    syncingMessage: String,
    conflictCount: Int,
    onDismiss: () -> Unit,
    onOpenHttp: () -> Unit,
    onOpenS3: () -> Unit,
    onOpenConflicts: () -> Unit,
    onSave: (String, String) -> Unit,
    onAutoSyncChanged: (Boolean) -> Unit,
    onHttpAutoSyncChanged: (Boolean) -> Unit,
    onTestConnection: (String, String) -> Unit,
    onSync: () -> Unit,
    onExportBackup: () -> Unit,
    onImportBackup: () -> Unit,
) = QhAppearanceScene("sync") {
    var url by rememberSaveable { mutableStateOf(initialUrl) }
    var token by rememberSaveable { mutableStateOf("") }
    var showToken by rememberSaveable { mutableStateOf(false) }
    var autoSync by rememberSaveable { mutableStateOf(initialAutoSync) }
    val order = qhOrder("sync", listOf("status", "providers", "recover"))
    QhAlertDialog(
        onDismissRequest = onDismiss,
        form = true,
        title = {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("同步与备份", modifier = Modifier.weight(1f), fontWeight = FontWeight.Bold)
                QhInfoButton(
                    "同步方式说明",
                    "登录清辉服务器后，同一账号的设备通过服务器同步。思源和 S3 仍可作备份。未配置清辉服务器时，可使用思源或 S3 同步。",
                )
            }
        },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 520.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                for (slot in order) {
                    when (slot) {
                        "status" -> {
                            SyncStatusLine(
                                syncing = syncing,
                                syncingMessage = syncingMessage,
                                syncStatus = syncStatus,
                                errorPrefixes = listOf("同步失败"),
                            )
                            if (!syncing && syncStatus.isBlank()) {
                                Text(
                                    if (lastSyncAt > 0L) {
                                        "上次同步：${DateTimeFormatter.ofPattern("M月d日 HH:mm", Locale.CHINA).format(Instant.ofEpochMilli(lastSyncAt).atZone(ZoneId.systemDefault()))}"
                                    } else {
                                        "尚未同步"
                                    },
                                    color = Muted,
                                    fontSize = 11.sp,
                                )
                            }
                        }
                        "providers" -> {
                            Text("清辉服务器", color = Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Text(
                                    if (httpConfigured) "服务器已配置" else "尚未配置服务器",
                                    modifier = Modifier.weight(1f),
                                    color = if (httpConfigured) Green else Muted,
                                    fontSize = 13.sp,
                                )
                                QhTextButton(onClick = onOpenHttp, modifier = Modifier.testTag("qh-sync-configure-http")) {
                                    Text(if (httpConfigured) "管理" else "配置")
                                }
                            }
                            if (httpConfigured) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    Text(
                                        "启动与任务变更时自动同步",
                                        modifier = Modifier.weight(1f),
                                        color = Ink,
                                        fontSize = 12.sp,
                                    )
                                    QhSwitch(checked = httpAutoSync, onCheckedChange = onHttpAutoSyncChanged)
                                }
                            }
                            QhHorizontalDivider()
                            Text("思源兼容同步（可选）", color = Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                            QhOutlinedTextField(
                                url,
                                { url = it },
                                label = { Text("思源服务器地址") },
                                placeholder = { Text("https://notes.example.com") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth().testTag("qh-siyuan-url"),
                            )
                            QhOutlinedTextField(
                                token,
                                { token = it },
                                label = {
                                    Text("API Token${if (tokenAlreadySaved) "（留空保留已保存值）" else ""}")
                                },
                                trailingIcon = {
                                    SecretVisibilityButton(showToken) { showToken = !showToken }
                                },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth().testTag("qh-siyuan-token"),
                                visualTransformation = secretTransformation(showToken),
                            )
                            QhInfoButton(
                                "思源连接说明",
                                "通过 HTTPS 同步思源的提醒、清单和分类。API Token 在本机加密保存。",
                            )
                            QhTextButton(
                                onClick = onOpenS3,
                                modifier = Modifier.align(Alignment.Start),
                            ) { Text("配置 S3 兼容存储同步") }
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Column(Modifier.weight(1f)) {
                                    Text("自动同步", color = Ink, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                                    Text("应用启动和本机任务变更时同步", color = Muted, fontSize = 11.sp)
                                }
                                QhSwitch(
                                    checked = autoSync,
                                    onCheckedChange = {
                                        autoSync = it
                                        onAutoSyncChanged(it)
                                    },
                                )
                            }
                            QhTextButton(
                                enabled = !syncing && url.trim().isNotEmpty(),
                                onClick = { onTestConnection(url, token) },
                                modifier = Modifier.align(Alignment.Start),
                            ) { Text("测试连接") }
                        }
                        "recover" -> {
                            QhHorizontalDivider()
                            Text("本地 JSON 备份", color = Ink, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                            Text(
                                "备份任务、分类、项目及思源同步状态，不包含服务器地址和 Token。恢复时只添加本机没有的数据。",
                                color = Muted,
                                fontSize = 11.sp,
                            )
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                QhTextButton(onClick = onExportBackup) { Text("导出备份") }
                                QhTextButton(onClick = onImportBackup) { Text("导入备份") }
                            }
                            if (conflictCount > 0) {
                                QhTextButton(onClick = onOpenConflicts) {
                                    Text("处理同步冲突（$conflictCount）")
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            QhButton(
                enabled = !syncing,
                onClick = {
                    onSave(url, token)
                    onSync()
                },
            ) {
                Text(if (syncing) "同步中…" else "保存并同步")
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss) { Text("关闭") } },
    )
}

@Composable
internal fun QhS3Settings(
    initialEndpoint: String,
    initialBucket: String,
    initialObjectKey: String,
    initialRegion: String,
    initialAccessKeyId: String,
    secretAlreadySaved: Boolean,
    syncing: Boolean,
    syncingMessage: String,
    syncStatus: String,
    onDismiss: () -> Unit,
    onSave: (String, String, String, String, String, String) -> Boolean,
    onTestConnection: () -> Unit,
    onSync: () -> Unit,
    onClear: () -> Unit,
) = QhAppearanceScene("backup") {
    var endpoint by rememberSaveable { mutableStateOf(initialEndpoint) }
    var bucket by rememberSaveable { mutableStateOf(initialBucket) }
    var objectKey by rememberSaveable { mutableStateOf(initialObjectKey) }
    var region by rememberSaveable { mutableStateOf(initialRegion) }
    var accessKeyId by rememberSaveable { mutableStateOf(initialAccessKeyId) }
    var secret by rememberSaveable { mutableStateOf("") }
    var showSecret by rememberSaveable { mutableStateOf(false) }
    var savedSecretAvailable by rememberSaveable { mutableStateOf(secretAlreadySaved) }
    var confirmClear by remember { mutableStateOf(false) }
    fun save(): Boolean {
        val saved = onSave(endpoint, bucket, objectKey, region, accessKeyId, secret)
        if (saved && secret.isNotBlank()) savedSecretAvailable = true
        return saved
    }
    val order = qhOrder("backup", listOf("remote", "history"))
    QhAlertDialog(
        onDismissRequest = onDismiss,
        form = true,
        title = {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("S3 兼容存储", modifier = Modifier.weight(1f), fontWeight = FontWeight.Bold)
                QhInfoButton(
                    "S3 连接说明",
                    "任务、分类、清单和看板以一个 JSON 对象保存。存储服务需支持 SigV4 条件写入。密钥在本机加密保存。自动同步可在思源同步设置中开启。仅本地 MinIO 测试使用 HTTP。",
                )
            }
        },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth().heightIn(max = 570.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                for (slot in order) {
                    if (slot == "remote") {
                        QhOutlinedTextField(
                            endpoint,
                            { endpoint = it },
                            label = { Text("Endpoint") },
                            placeholder = { Text("https://s3.example.com") },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth().testTag("qh-s3-endpoint"),
                        )
                        QhOutlinedTextField(bucket, { bucket = it }, label = { Text("Bucket") }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("qh-s3-bucket"))
                        QhOutlinedTextField(objectKey, { objectKey = it }, label = { Text("对象路径") }, placeholder = { Text("qinghui/tasks.json") }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("qh-s3-object-key"))
                        QhOutlinedTextField(region, { region = it }, label = { Text("Region") }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("qh-s3-region"))
                        QhOutlinedTextField(accessKeyId, { accessKeyId = it }, label = { Text("Access Key ID") }, singleLine = true, modifier = Modifier.fillMaxWidth().testTag("qh-s3-access-key"))
                        QhOutlinedTextField(
                            secret,
                            { secret = it },
                            label = {
                                Text(
                                    if (savedSecretAvailable) {
                                        "Secret Access Key（留空保留已保存值）"
                                    } else {
                                        "Secret Access Key"
                                    },
                                )
                            },
                            trailingIcon = {
                                SecretVisibilityButton(showSecret) { showSecret = !showSecret }
                            },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth().testTag("qh-s3-secret"),
                            visualTransformation = secretTransformation(showSecret),
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            QhTextButton(
                                onClick = { confirmClear = true },
                            ) { Text("清除配置", color = HighRed) }
                            QhTextButton(
                                enabled = !syncing,
                                onClick = { if (save()) onTestConnection() },
                            ) { Text("测试连接") }
                        }
                    } else {
                        if (syncing || syncStatus.isNotBlank()) Text("最近备份", color = Ink, fontWeight = FontWeight.Medium)
                        SyncStatusLine(
                            syncing = syncing,
                            syncingMessage = syncingMessage,
                            syncStatus = syncStatus,
                            errorPrefixes = listOf("同步失败", "S3 连接失败"),
                        )
                    }
                }
            }
        },
        confirmButton = {
            QhButton(
                enabled = !syncing,
                onClick = { if (save()) onSync() },
            ) {
                Text(if (syncing) "同步中…" else "保存并同步")
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss) { Text("关闭") } },
    )
    if (confirmClear) {
        QhAlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("清除 S3 配置？") },
            text = {
                Text("将删除本机保存的 Endpoint、Bucket、Access Key 和加密密钥。已上传的云端对象不会被删除。")
            },
            confirmButton = {
                QhTextButton(onClick = {
                    onClear()
                    endpoint = ""
                    bucket = ""
                    objectKey = "qinghui/tasks.json"
                    region = "us-east-1"
                    accessKeyId = ""
                    secret = ""
                    savedSecretAvailable = false
                    confirmClear = false
                }) { Text("清除", color = HighRed) }
            },
            dismissButton = {
                QhTextButton(onClick = { confirmClear = false }) { Text("取消") }
            },
        )
    }
}

@Composable
private fun SecretVisibilityButton(
    visible: Boolean,
    onToggle: () -> Unit,
) {
    QhIconButton(onClick = onToggle) {
        QhIcon(
            if (visible) QhIcons.Filled.VisibilityOff else QhIcons.Filled.Visibility,
            contentDescription = if (visible) "隐藏" else "显示",
            tint = MutedStrong,
        )
    }
}

private fun secretTransformation(visible: Boolean): VisualTransformation =
    if (visible) VisualTransformation.None else PasswordVisualTransformation()

@Composable
private fun SyncStatusLine(
    syncing: Boolean,
    syncingMessage: String,
    syncStatus: String,
    errorPrefixes: List<String>,
) {
    if (syncing) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            QhCircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
            Text(syncingMessage, color = Blue, fontSize = 12.sp)
        }
    } else if (syncStatus.isNotBlank()) {
        Text(
            syncStatus,
            color = if (errorPrefixes.any(syncStatus::startsWith)) HighRed else Muted,
            fontSize = 11.sp,
        )
    }
}

package com.qinghui.tasks

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.SoftwareKeyboardController
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.agent.AgentModelConfigStore
import com.qinghui.tasks.agent.AgentRuntimeHost
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhAgentTypingIndicator
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhContextAction
import com.qinghui.tasks.design.QhContextMenu
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSpinner
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar
import kotlinx.coroutines.flow.collectLatest
import org.json.JSONArray
import org.json.JSONObject

private data class AgentChatMessage(val id: String, val user: Boolean, val text: String)
private data class AgentToolView(val callId: String, val name: String, val status: String)
private data class AgentApprovalView(val operationId: String, val name: String, val arguments: String)
private data class AgentConversationView(val id: String, val title: String, val current: Boolean)
private data class AgentResultView(
    val callId: String,
    val toolName: String,
    val taskId: String,
    val title: String,
    val dueDate: String,
    val dueTime: String,
    val projectId: String,
    val deleted: Boolean,
    val failed: Boolean,
)

private fun Modifier.clearFocusOnTap(
    focusManager: FocusManager,
    keyboardController: SoftwareKeyboardController?,
): Modifier = pointerInput(Unit) {
    detectTapGestures {
        focusManager.clearFocus(force = true)
        keyboardController?.hide()
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun AgentPage(
    onOpenTask: (String) -> Unit = {},
    onTaskChanged: () -> Unit = {},
    projectNames: Map<String, String> = emptyMap(),
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val host = remember(context) { AgentRuntimeHost.shared(context) }
    val configStore = remember(context) { AgentModelConfigStore(context) }
    var configured by remember { mutableStateOf(host.hasConfig()) }
    var connecting by remember { mutableStateOf(host.hasConfig() && !host.isAgentReady()) }
    var online by remember { mutableStateOf(true) }
    var messages by remember { mutableStateOf<List<AgentChatMessage>>(emptyList()) }
    var streamingText by remember { mutableStateOf("") }
    var runStatus by remember { mutableStateOf("idle") }
    var markdownByMessage by remember { mutableStateOf<Map<String, List<MarkdownBlock>>>(emptyMap()) }
    var truncatedMessages by remember { mutableStateOf<Set<String>>(emptySet()) }
    var streamingMarkdown by remember { mutableStateOf<List<MarkdownBlock>?>(null) }
    var streamingTruncated by remember { mutableStateOf(false) }
    var markdownConversationId by remember { mutableStateOf("") }
    var tools by remember { mutableStateOf<List<AgentToolView>>(emptyList()) }
    var results by remember { mutableStateOf<List<AgentResultView>>(emptyList()) }
    var approval by remember { mutableStateOf<AgentApprovalView?>(null) }
    var error by remember { mutableStateOf("") }
    var draft by remember { mutableStateOf("") }
    var showSettings by remember { mutableStateOf(false) }
    var showHistory by remember { mutableStateOf(false) }
    var contextMessage by remember { mutableStateOf<AgentChatMessage?>(null) }
    var selectionMessageId by remember { mutableStateOf<String?>(null) }
    val hostState by host.state.collectAsState()
    val clipboard = LocalClipboardManager.current
    var conversations by remember { mutableStateOf<List<AgentConversationView>>(emptyList()) }
    var renameTarget by remember { mutableStateOf<AgentConversationView?>(null) }
    var renameText by remember { mutableStateOf("") }
    var deleteTarget by remember { mutableStateOf<AgentConversationView?>(null) }
    val listState = rememberLazyListState()
    var imeWasVisible by remember { mutableStateOf(false) }
    val imeVisible = WindowInsets.isImeVisible

    LaunchedEffect(imeVisible) {
        if (imeWasVisible && !imeVisible) {
            focusManager.clearFocus(force = true)
        }
        imeWasVisible = imeVisible
    }

    fun applyEvent(event: JSONObject) {
        when (event.optString("type")) {
            "agentReady" -> {
                configured = true
                connecting = false
                error = ""
                runStatus = "idle"
                contextMessage = null
                selectionMessageId = null
            }
            "agentConnecting" -> {
                connecting = true
                error = ""
            }
            "agentConnectivity" -> online = event.optBoolean("online", true)
            "agentConfigMissing" -> {
                configured = false
                connecting = false
            }
            "agentSnapshot" -> {
                connecting = false
                runStatus = event.optString("status", "idle")
                val next = mutableListOf<AgentChatMessage>()
                val rawMessages = event.optJSONArray("messages") ?: JSONArray()
                for (index in 0 until rawMessages.length()) {
                    val item = rawMessages.optJSONObject(index) ?: continue
                    val text = item.optString("text", "")
                    if (text.isBlank()) continue
                    next += AgentChatMessage(
                        id = item.optString("id", index.toString()),
                        user = item.optString("role") == "user",
                        text = text,
                    )
                }
                messages = next
                streamingText = event.optString("streamingText", "")
                val rawTools = event.optJSONArray("tools") ?: JSONArray()
                tools = buildList {
                    for (index in 0 until rawTools.length()) {
                        val item = rawTools.optJSONObject(index) ?: continue
                        add(
                            AgentToolView(
                                callId = item.optString("callId"),
                                name = item.optString("name"),
                                status = item.optString("status"),
                            ),
                        )
                    }
                }
                val rawResults = event.optJSONArray("results") ?: JSONArray()
                results = buildList {
                    for (index in 0 until rawResults.length()) {
                        val item = rawResults.optJSONObject(index) ?: continue
                        val task = item.optJSONObject("task")
                        add(
                            AgentResultView(
                                callId = item.optString("callId"),
                                toolName = item.optString("toolName"),
                                taskId = task?.optString("id").orEmpty(),
                                title = task?.optString("title").orEmpty(),
                                dueDate = task?.optString("dueDate").orEmpty(),
                                dueTime = task?.optString("dueTime").orEmpty(),
                                projectId = task?.optString("projectId").orEmpty(),
                                deleted = item.optBoolean("deleted"),
                                failed = item.optBoolean("isError"),
                            ),
                        )
                    }
                }
                val failure = event.optJSONObject("failure")
                if (failure != null) {
                    error = failure.optString("detail").ifBlank {
                        failure.optString("reason")
                    }
                }
                if (event.optString("status") == "idle") approval = null
            }
            "agentMarkdown" -> {
                val conversationId = event.optString("conversationId")
                val reset = event.optBoolean("reset") || conversationId != markdownConversationId
                val next = if (reset) mutableMapOf() else markdownByMessage.toMutableMap()
                val nextTruncated = if (reset) mutableSetOf() else truncatedMessages.toMutableSet()
                markdownConversationId = conversationId
                val raw = event.optJSONArray("messages") ?: JSONArray()
                for (index in 0 until raw.length()) {
                    val item = raw.optJSONObject(index) ?: continue
                    val id = item.optString("id")
                    next[id] = parseMarkdownBlocks(item.optJSONArray("blocks"))
                    if (item.optBoolean("truncated")) nextTruncated.add(id) else nextTruncated.remove(id)
                }
                markdownByMessage = next
                truncatedMessages = nextTruncated
                val streaming = event.optJSONObject("streaming")
                streamingMarkdown = streaming?.let { parseMarkdownBlocks(it.optJSONArray("blocks")) }
                streamingTruncated = streaming?.optBoolean("truncated") == true
            }
            "agentApproval" -> {
                approval = AgentApprovalView(
                    operationId = event.optString("operationId"),
                    name = event.optString("name"),
                    arguments = event.optJSONObject("arguments")?.toString(2).orEmpty(),
                )
            }
            "agentHistory" -> {
                val raw = event.optJSONArray("conversations") ?: JSONArray()
                conversations = buildList {
                    for (index in 0 until raw.length()) {
                        val item = raw.optJSONObject(index) ?: continue
                        add(
                            AgentConversationView(
                                id = item.optString("id"),
                                title = item.optString("title", "新会话"),
                                current = item.optBoolean("current"),
                            ),
                        )
                    }
                }
            }
            "agentTaskChanged" -> onTaskChanged()
            "agentError" -> {
                connecting = false
                runStatus = "idle"
                error = event.optString("message", "助手暂时不可用")
            }
        }
    }

    LaunchedEffect(host) {
        host.lastSnapshot()?.let { raw ->
            runCatching { applyEvent(JSONObject(raw)) }
        }
        host.lastMarkdown()?.let { raw ->
            runCatching { applyEvent(raw) }
        }
        host.events.collectLatest { event -> applyEvent(event) }
    }

    val awaitingReply = hostState.awaitingReply
    LaunchedEffect(messages.size, tools.size, results.size, streamingText.isNotBlank(), awaitingReply) {
        val count = messages.size + tools.size + results.size +
            (if (streamingText.isNotBlank()) 1 else 0) +
            (if (awaitingReply) 1 else 0)
        if (count > 0) listState.animateScrollToItem(count - 1)
    }

    Column(modifier.fillMaxSize()) {
        QhTopAppBar(
            modifier = Modifier.clearFocusOnTap(focusManager, keyboardController),
            title = { Text("助手", style = MaterialTheme.typography.headlineSmall) },
            actions = {
                QhIconButton(
                    onClick = {
                        focusManager.clearFocus(force = true)
                        keyboardController?.hide()
                        host.newConversation()
                    },
                    enabled = configured && !connecting,
                ) { QhIcon(Icons.Filled.Add, "新会话") }
                QhIconButton(
                    onClick = {
                        focusManager.clearFocus(force = true)
                        keyboardController?.hide()
                        showHistory = true
                        host.requestHistory()
                    },
                    enabled = configured && !connecting,
                ) { QhIcon(Icons.Filled.List, "历史") }
                QhIconButton(onClick = {
                    focusManager.clearFocus(force = true)
                    keyboardController?.hide()
                    showSettings = true
                }) {
                    QhIcon(Icons.Filled.Settings, "设置")
                }
            },
        )
        if (messages.isEmpty() && streamingText.isEmpty() && !awaitingReply) {
            Box(
                Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .clearFocusOnTap(focusManager, keyboardController)
                    .padding(horizontal = QhSpacing.xl),
                contentAlignment = Alignment.Center,
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(QhSpacing.md),
                ) {
                    if (connecting) {
                        QhSpinner()
                        Text(
                            "正在连接助手",
                            style = MaterialTheme.typography.bodyMedium,
                            color = Muted,
                        )
                    } else {
                        Box(
                            Modifier.size(64.dp).background(BlueSoft, CircleShape),
                            contentAlignment = Alignment.Center,
                        ) {
                            QhIcon(Icons.Outlined.Assistant, null, tint = Blue, size = 30.dp)
                        }
                        Text("清辉助手", style = MaterialTheme.typography.titleLarge, color = Ink)
                        Text(
                            if (configured) {
                                "可以直接创建、整理和查询任务。"
                            } else {
                                "模型尚未配置。填写接口地址、模型和 API Key 后开始。"
                            },
                            style = MaterialTheme.typography.bodyMedium,
                            color = Muted,
                            textAlign = TextAlign.Center,
                        )
                        if (!configured) {
                            QhButton(onClick = {
                                focusManager.clearFocus(force = true)
                                keyboardController?.hide()
                                showSettings = true
                            }) { Text("配置模型") }
                        } else {
                            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                                listOf(
                                    "明天下午三点提醒我交周报",
                                    "这周还有哪些没完成的任务",
                                    "把「整理书桌」移到生活清单",
                                ).forEach { suggestion ->
                                    QhChip(
                                        label = suggestion,
                                        selected = false,
                                        onClick = { draft = suggestion },
                                        modifier = Modifier.fillMaxWidth(),
                                        variant = QhChipVariant.Filter,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        } else {
            LazyColumn(
                state = listState,
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .clearFocusOnTap(focusManager, keyboardController),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(
                    horizontal = QhSpacing.md,
                    vertical = QhSpacing.sm,
                ),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                items(messages, key = { it.id }) { message ->
                    AgentMessageRow(
                        message = message,
                        markdown = markdownByMessage[message.id],
                        truncated = message.id in truncatedMessages,
                        selectable = selectionMessageId == message.id,
                        onLongPress = { contextMessage = it },
                        onTap = {
                            if (selectionMessageId == message.id) selectionMessageId = null
                        },
                        onOpenLink = { openExternalLink(context, it) },
                    )
                }
                if (streamingText.isNotBlank()) {
                    item("streaming") {
                        AgentMessageRow(
                            message = AgentChatMessage("streaming", user = false, text = streamingText),
                            markdown = streamingMarkdown,
                            truncated = streamingTruncated,
                            onLongPress = null,
                            onOpenLink = { openExternalLink(context, it) },
                        )
                    }
                }
                items(tools, key = { it.callId }) { tool ->
                    AgentToolRow(tool)
                }
                items(results, key = { "result-${it.callId}" }) { result ->
                    AgentResultCard(
                        result = result,
                        onOpenTask = { taskId ->
                            focusManager.clearFocus(force = true)
                            keyboardController?.hide()
                            onOpenTask(taskId)
                        },
                        projectNames = projectNames,
                    )
                }
                if (awaitingReply && streamingText.isBlank() &&
                    tools.none { it.status == "running" || it.status == "pending" } &&
                    error.isBlank()
                ) {
                    item("typing") {
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Start) {
                            QhAgentTypingIndicator(Modifier.fillMaxWidth(0.86f))
                        }
                    }
                }
            }
        }
        if (!online) {
            Text(
                "网络不可用，恢复连接后可继续。",
                color = Amber,
                style = MaterialTheme.typography.bodySmall,
                modifier = Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md),
            )
        }
        if (error.isNotBlank()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    error,
                    color = HighRed,
                    style = MaterialTheme.typography.bodySmall,
                    modifier = Modifier.weight(1f),
                )
                QhTextButton(
                    enabled = configured && hostState.agentReady && messages.any { it.user },
                    onClick = {
                        val lastUser = messages.lastOrNull { it.user }?.text.orEmpty()
                        if (lastUser.isNotBlank()) {
                            error = ""
                            host.send(lastUser)
                        }
                    },
                ) { Text("重试") }
            }
        }
        if (selectionMessageId != null) {
            Text(
                "长按文字选择，点按气泡退出选择",
                modifier = Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md),
                color = Muted,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        AgentComposer(
            draft = draft,
            onDraftChange = { draft = it },
            configured = configured,
            enabled = configured && online && !connecting && hostState.agentReady,
            busy = runStatus != "idle" || awaitingReply || streamingText.isNotBlank() ||
                tools.any { it.status == "running" || it.status == "pending" },
            onSend = {
                error = ""
                selectionMessageId = null
                host.send(draft)
                draft = ""
            },
            onStop = {
                runStatus = "idle"
                host.stopGeneration()
            },
        )
    }

    if (showHistory) {
        QhAlertDialog(
            onDismissRequest = { showHistory = false },
            title = { Text("会话历史") },
            text = {
                if (conversations.isEmpty()) {
                    Text("暂无会话", color = Muted)
                } else {
                    LazyColumn(Modifier.heightIn(max = 360.dp)) {
                        items(conversations, key = { it.id }) { conversation ->
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        host.openConversation(conversation.id)
                                        showHistory = false
                                    }
                                    .semantics {
                                        role = Role.Button
                                        contentDescription = "打开会话 ${conversation.title}"
                                    }
                                    .padding(vertical = QhSpacing.sm),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    conversation.title,
                                    style = MaterialTheme.typography.bodyLarge,
                                    color = Ink,
                                    modifier = Modifier.weight(1f),
                                )
                                if (conversation.current) {
                                    Text("当前", style = MaterialTheme.typography.bodySmall, color = Blue)
                                }
                                QhTextButton(onClick = {
                                    renameTarget = conversation
                                    renameText = conversation.title
                                }) { Text("改名") }
                                QhTextButton(onClick = { deleteTarget = conversation }) { Text("删除") }
                            }
                        }
                    }
                }
            },
            confirmButton = {
                QhTextButton(onClick = { showHistory = false }) { Text("关闭") }
            },
        )
    }

    renameTarget?.let { target ->
        QhAlertDialog(
            onDismissRequest = { renameTarget = null },
            title = { Text("重命名会话") },
            text = {
                QhOutlinedTextField(
                    value = renameText,
                    onValueChange = { renameText = it },
                    label = { Text("会话名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                QhTextButton(
                    enabled = renameText.isNotBlank(),
                    onClick = {
                        host.renameConversation(target.id, renameText.trim())
                        renameTarget = null
                    },
                ) { Text("保存") }
            },
            dismissButton = {
                QhTextButton(onClick = { renameTarget = null }) { Text("取消") }
            },
        )
    }

    deleteTarget?.let { target ->
        QhConfirmDialog(
            title = "删除会话？",
            message = "删除后从历史中移除，当前会话会切换到新会话。",
            confirmLabel = "删除",
            onConfirm = {
                host.deleteConversation(target.id)
                deleteTarget = null
            },
            onDismiss = { deleteTarget = null },
        )
    }

    if (showSettings) {
        AgentSettingsPage(
            initial = configStore.loadDraft(),
            onDismiss = { showSettings = false },
            onSave = { baseUrl, model, apiKey, tools, prompt ->
                val previous = configStore.loadDraft()
                val saved = configStore.saveSettings(baseUrl, model, apiKey, tools, prompt)
                if (saved) {
                    val restart = previous.baseUrl != baseUrl ||
                        previous.model != model ||
                        apiKey.isNotBlank()
                    configured = true
                    error = ""
                    showSettings = false
                    if (restart) {
                        connecting = true
                        host.recreateWebView()
                    }
                }
                saved
            },
        )
    }

    contextMessage?.let { message ->
        val markdown = markdownByMessage[message.id]
        val plain = markdown?.let { markdownPlainText(it) } ?: message.text
        QhContextMenu(
            title = if (message.user) "你的消息" else "助手回复",
            actions = buildList {
                add(QhContextAction("复制文本") {
                    clipboard.setText(AnnotatedString(plain))
                })
                if (!message.user) {
                    add(QhContextAction("复制 Markdown") {
                        clipboard.setText(AnnotatedString(message.text))
                    })
                }
                add(QhContextAction("选择文本") {
                    selectionMessageId = message.id
                })
            },
            onDismiss = { contextMessage = null },
        )
    }

    approval?.let { pending ->
        QhConfirmDialog(
            title = "允许执行工具？",
            message = "${pending.name}\n\n${pending.arguments}",
            confirmLabel = "允许一次",
            onConfirm = {
                host.approveInRuntime(pending.operationId, true)
                approval = null
            },
            onDismiss = {
                host.approveInRuntime(pending.operationId, false)
                approval = null
            },
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AgentMessageRow(
    message: AgentChatMessage,
    markdown: List<MarkdownBlock>?,
    truncated: Boolean = false,
    selectable: Boolean = false,
    onLongPress: ((AgentChatMessage) -> Unit)? = null,
    onTap: () -> Unit = {},
    onOpenLink: (String) -> Unit,
) {
    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = if (message.user) Arrangement.End else Arrangement.Start,
    ) {
        Surface(
            color = if (message.user) BlueSoft else com.qinghui.tasks.Surface,
            shape = androidx.compose.foundation.shape.RoundedCornerShape(QhRadius.input),
            modifier = Modifier.fillMaxWidth(0.86f).combinedClickable(
                onClick = onTap,
                onLongClickLabel = "消息操作",
                onLongClick = if (selectable) {
                    null
                } else {
                    onLongPress?.let { handler -> { handler(message) } }
                },
            ),
        ) {
            if (!message.user && markdown != null) {
                QhMarkdownMessage(
                    blocks = markdown,
                    fallback = message.text,
                    truncated = truncated,
                    selectable = selectable,
                    modifier = Modifier.padding(QhSpacing.sm),
                    onOpenLink = onOpenLink,
                )
            } else {
                val body: @Composable () -> Unit = {
                    Text(
                        message.text,
                        style = MaterialTheme.typography.bodyLarge,
                        color = Ink,
                        modifier = Modifier.padding(QhSpacing.sm),
                    )
                }
                if (selectable) {
                    SelectionContainer { body() }
                } else {
                    body()
                }
            }
        }
    }
}

@Composable
private fun AgentToolRow(tool: AgentToolView) {
    val label = when (tool.status) {
        "pending" -> "等待执行"
        "running" -> "执行中"
        "done" -> "已完成"
        else -> tool.status
    }
    Surface(
        color = ControlSurface,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(QhRadius.md),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            Modifier
                .padding(QhSpacing.sm)
                .semantics(mergeDescendants = true) {
                    contentDescription = "工具 ${tool.name}，$label"
                },
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(tool.name, style = MaterialTheme.typography.labelLarge, color = Ink)
            Text(label, style = MaterialTheme.typography.bodySmall, color = Muted)
        }
    }
}

@Composable
private fun AgentResultCard(
    result: AgentResultView,
    onOpenTask: (String) -> Unit,
    projectNames: Map<String, String>,
) {
    Surface(
        color = ControlSurface,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(QhRadius.md),
        modifier = Modifier
            .fillMaxWidth()
            .then(
                if (result.taskId.isNotBlank() && !result.deleted) {
                    Modifier
                        .clickable { onOpenTask(result.taskId) }
                        .semantics {
                            role = Role.Button
                            contentDescription = "打开任务 ${result.title}"
                        }
                } else {
                    Modifier
                },
            ),
    ) {
        Column(
            Modifier.padding(QhSpacing.sm),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(
                if (result.deleted) "任务已移到最近删除" else result.title.ifBlank { "任务已更新" },
                style = MaterialTheme.typography.titleSmall,
                color = if (result.failed) HighRed else Ink,
            )
            val schedule = listOf(result.dueDate, result.dueTime).filter { it.isNotBlank() }.joinToString(" ")
            if (schedule.isNotBlank()) {
                Text(schedule, style = MaterialTheme.typography.bodySmall, color = MutedStrong)
            }
            if (result.projectId.isNotBlank()) {
                Text(
                    "清单：${projectNames[result.projectId] ?: result.projectId}",
                    style = MaterialTheme.typography.bodySmall,
                    color = Muted,
                )
            }
        }
    }
}

@Composable
private fun AgentComposer(
    draft: String,
    onDraftChange: (String) -> Unit,
    configured: Boolean,
    enabled: Boolean,
    busy: Boolean,
    onSend: () -> Unit,
    onStop: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .imePadding()
            .navigationBarsPadding()
            .padding(horizontal = QhSpacing.md, vertical = QhSpacing.sm),
        horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        verticalAlignment = Alignment.Bottom,
    ) {
        QhOutlinedTextField(
            value = draft,
            onValueChange = onDraftChange,
            modifier = Modifier.weight(1f),
            enabled = enabled,
            placeholder = { Text(if (configured) "输入任务或问题" else "配置模型后开始") },
            minLines = 1,
            maxLines = 5,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
            keyboardActions = KeyboardActions(
                onSend = {
                    if (enabled && !busy && draft.isNotBlank()) onSend()
                },
            ),
        )
        if (busy) {
            QhButton(onClick = onStop, variant = QhButtonVariant.Secondary) { Text("停止") }
        } else {
            QhButton(
                onClick = { if (draft.isNotBlank()) onSend() },
                enabled = enabled && draft.isNotBlank(),
                variant = QhButtonVariant.Primary,
            ) { Text("发送") }
        }
    }
}

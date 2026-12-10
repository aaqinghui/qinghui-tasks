package com.qinghui.tasks

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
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
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.SoftwareKeyboardController
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.agent.AgentModelCatalog
import com.qinghui.tasks.agent.AgentModelConfigStore
import com.qinghui.tasks.agent.AgentModelEntry
import com.qinghui.tasks.agent.AgentPromptStore
import com.qinghui.tasks.agent.AgentProviderProfile
import com.qinghui.tasks.agent.AgentRuntimeHost
import com.qinghui.tasks.agent.AgentToolCatalog
import com.qinghui.tasks.design.QhAgentModelItem
import com.qinghui.tasks.design.QhAgentModelMenu
import com.qinghui.tasks.design.QhAgentPromptChip
import com.qinghui.tasks.design.QhAlertDialog
import com.qinghui.tasks.design.QhAssistantPage
import com.qinghui.tasks.design.QhAgentTypingIndicator
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhContextAction
import com.qinghui.tasks.design.QhContextMenu
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhMenu
import com.qinghui.tasks.design.QhMenuOption
import com.qinghui.tasks.design.QhMenuSection
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhSpinner
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

private enum class AgentSubPage { History, Settings, Providers, Prompts, SystemPrompt, Tools }

private fun Modifier.clearFocusOnTap(
    focusManager: FocusManager,
    keyboardController: SoftwareKeyboardController?,
): Modifier = pointerInput(Unit) {
    detectTapGestures {
        focusManager.clearFocus(force = true)
        keyboardController?.hide()
    }
}

/**
 * Assistant page: observes the process-scoped [AgentRuntimeHost], renders snapshots, markdown,
 * thinking and tool calls, and owns the sub-pages (history, settings, providers, prompts, system
 * prompt, tools).
 *
 * State is derived from host events rather than replayed locally. Approvals are dismissed when the
 * runtime goes idle, and destructive writes require a second confirmation. Do not add network or
 * database calls here; the host and its tool store own them. Harmony counterpart:
 * harmony/entry/src/main/ets/components/AgentPage.ets; shared UX: docs/AGENT_PAGE_UX.md.
 */
@OptIn(ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)
@Composable
internal fun AgentPage(
    onOpenTask: (String) -> Unit = {},
    onTaskChanged: () -> Unit = {},
    onPageOpenChange: (Boolean) -> Unit = {},
    projectNames: Map<String, String> = emptyMap(),
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val host = remember(context) { AgentRuntimeHost.shared(context) }
    val configStore = remember(context) { AgentModelConfigStore(context) }
    val promptStore = remember(context) { AgentPromptStore(context) }
    val scope = rememberCoroutineScope()

    // Page state mirrored from the host; the host remains the source of truth for messages.
    var profiles by remember { mutableStateOf(configStore.profiles()) }
    var activeProfileId by remember { mutableStateOf(configStore.activeProfileId()) }
    var activeProfileHasKey by remember {
        mutableStateOf(configStore.hasKeyForProfile(configStore.activeProfileId()))
    }
    var thinkingLevel by remember { mutableStateOf(configStore.thinkingLevel()) }
    var configured by remember { mutableStateOf(host.hasConfig()) }
    var connecting by remember { mutableStateOf(host.hasConfig() && !host.isAgentReady()) }
    var online by remember { mutableStateOf(true) }
    var messages by remember { mutableStateOf<List<AgentChatMessage>>(emptyList()) }
    var streaming by remember { mutableStateOf<AgentChatMessage?>(null) }
    var runStatus by remember { mutableStateOf("idle") }
    var markdownByMessage by remember { mutableStateOf<Map<String, List<MarkdownBlock>>>(emptyMap()) }
    var truncatedMessages by remember { mutableStateOf<Set<String>>(emptySet()) }
    var streamingMarkdown by remember { mutableStateOf<List<MarkdownBlock>?>(null) }
    var streamingTruncated by remember { mutableStateOf(false) }
    var markdownConversationId by remember { mutableStateOf("") }
    var approval by remember { mutableStateOf<AgentApprovalView?>(null) }
    var deleteConfirm by remember { mutableStateOf<AgentApprovalView?>(null) }
    var error by remember { mutableStateOf("") }
    var draft by remember { mutableStateOf("") }
    var subPage by remember { mutableStateOf<AgentSubPage?>(null) }
    var contextMessage by remember { mutableStateOf<AgentChatMessage?>(null) }
    var selectionMessageId by remember { mutableStateOf<String?>(null) }
    var thinkingExpanded by remember { mutableStateOf<Set<String>>(emptySet()) }
    var toolExpanded by remember { mutableStateOf<Set<String>>(emptySet()) }
    var followLatest by remember { mutableStateOf(true) }
    var contentRevision by remember { mutableIntStateOf(0) }
    var historyLoading by remember { mutableStateOf(false) }
    var historyError by remember { mutableStateOf("") }
    var conversations by remember { mutableStateOf<List<AgentConversationView>>(emptyList()) }
    var catalog by remember { mutableStateOf(AgentModelCatalog.parse(host.lastModels())?.toUi()) }
    var catalogLoading by remember { mutableStateOf(false) }
    var catalogError by remember { mutableStateOf("") }
    var thinkingMenuOpen by remember { mutableStateOf(false) }
    var promptItems by remember { mutableStateOf(promptStore.list().map { AgentPromptItem(it.id, it.label, it.content) }) }
    var enabledTools by remember { mutableStateOf(configStore.loadDraft().enabledTools) }
    var systemPrompt by remember { mutableStateOf(configStore.promptTemplate()) }
    val hostState by host.state.collectAsState()
    val pageActive = LocalMainPageActive.current
    val clipboard = LocalClipboardManager.current
    val listState = rememberLazyListState()
    val composerFocus = remember { FocusRequester() }
    var imeWasVisible by remember { mutableStateOf(false) }
    val imeVisible = WindowInsets.isImeVisible

    fun reloadPrompts() {
        promptItems = promptStore.list().map { AgentPromptItem(it.id, it.label, it.content) }
    }

    fun reloadProfiles() {
        profiles = configStore.profiles()
        activeProfileId = configStore.activeProfileId()
        activeProfileHasKey = configStore.hasKeyForProfile(activeProfileId)
        configured = activeProfileHasKey &&
            profiles.firstOrNull { it.id == activeProfileId }?.selectedModel?.isNotBlank() == true
    }

    /** Remote models are only requested after the user confirms the refresh action. */
    fun requestRemoteModels() {
        if (catalogLoading) return
        if (!host.isAgentReady()) {
            catalogError = "助手尚未连接，请稍后再试"
            return
        }
        catalogError = ""
        catalog = null
        catalogLoading = true
        host.requestModels()
    }

    fun openPage(page: AgentSubPage) {
        focusManager.clearFocus(force = true)
        keyboardController?.hide()
        if (page == AgentSubPage.History) {
            historyLoading = true
            historyError = ""
            host.requestHistory()
        }
        subPage = page
        onPageOpenChange(true)
    }

    fun closePage() {
        subPage = null
        onPageOpenChange(false)
    }

    LaunchedEffect(pageActive) {
        // Switching main sections closes child pages so back always returns to the visible section.
        if (!pageActive && subPage != null) {
            closePage()
        }
    }

    fun resetConversationView() {
        messages = emptyList()
        streaming = null
        approval = null
        error = ""
        runStatus = "idle"
        markdownByMessage = emptyMap()
        streamingMarkdown = null
        thinkingExpanded = emptySet()
        toolExpanded = emptySet()
    }

    fun approve(view: AgentApprovalView, allow: Boolean) {
        host.approveInRuntime(view.operationId, allow)
        approval = null
        deleteConfirm = null
    }

    // Host events drive the conversation; explicit local resets (for example deleting the
    // current conversation) also mutate it.
    fun applyEvent(event: JSONObject) {
        when (event.optString("type")) {
            "agentReady" -> {
                configured = true
                connecting = false
                error = ""
                runStatus = "idle"
                contextMessage = null
                selectionMessageId = null
                if (historyLoading && subPage == AgentSubPage.History) {
                    host.requestHistory()
                }
            }
            "agentConnecting" -> {
                connecting = true
                error = ""
            }
            "agentConnectivity" -> online = event.optBoolean("online", true)
            "agentConfigMissing" -> {
                configured = false
                connecting = false
                catalogLoading = false
                historyLoading = false
            }
            "agentSnapshot" -> {
                connecting = false
                runStatus = event.optString("status", "idle")
                messages = parseSnapshotMessages(event.optJSONArray("messages"))
                streaming = parseStreaming(event)
                contentRevision++
                val failure = event.optJSONObject("failure")
                if (failure != null && error.isBlank()) {
                    error = failure.optString("detail").ifBlank { failure.optString("reason") }
                }
                if (event.optString("status") == "idle") {
                    // Idle means the runtime dropped the approval; resolve it as rejected locally.
                    approval?.let { host.approveInRuntime(it.operationId, false) }
                    approval = null
                    deleteConfirm = null
                }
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
                val streamingObject = event.optJSONObject("streaming")
                streamingMarkdown = streamingObject?.let { parseMarkdownBlocks(it.optJSONArray("blocks")) }
                streamingTruncated = streamingObject?.optBoolean("truncated") == true
                contentRevision++
            }
            "agentApproval" -> {
                approval = parseApproval(event)
            }
            "agentApprovalResolved" -> {
                val operationId = event.optString("operationId")
                if (approval?.operationId == operationId) {
                    approval = null
                    deleteConfirm = null
                }
            }
            "agentModels" -> {
                val parsed = AgentModelCatalog.parse(event.toString())
                if (parsed != null) {
                    catalog = parsed.toUi()
                    catalogError = ""
                } else {
                    catalogError = "模型列表暂不可用"
                }
                catalogLoading = false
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
                                updatedAt = item.optLong("updatedAt", 0L),
                            ),
                        )
                    }
                }
                historyLoading = false
                historyError = ""
            }
            "agentTaskChanged" -> onTaskChanged()
            "agentError" -> {
                connecting = false
                runStatus = "idle"
                error = event.optString("message", "助手暂时不可用")
                historyLoading = false
                historyError = error
                catalogLoading = false
                catalogError = error
            }
        }
    }

    // Replay the host's cached snapshots before subscribing, so a recomposed page is never blank.
    LaunchedEffect(host) {
        host.lastSnapshot()?.let { raw ->
            runCatching { applyEvent(JSONObject(raw)) }
        }
        host.lastMarkdown()?.let { raw ->
            runCatching { applyEvent(raw) }
        }
        host.lastModels()?.let { raw ->
            runCatching { applyEvent(JSONObject(raw)) }
        }
        host.lastApproval()?.let { raw ->
            runCatching { applyEvent(JSONObject(raw)) }
        }
        host.events.collectLatest { event -> applyEvent(event) }
    }

    LaunchedEffect(imeVisible) {
        // Losing the IME must clear Compose focus too, or the caret stays active without a keyboard.
        if (imeWasVisible && !imeVisible) {
            focusManager.clearFocus(force = true)
        }
        imeWasVisible = imeVisible
    }

    // Follow the latest message only while the user has not scrolled away; contentRevision covers
    // markdown blocks that change without changing the snapshot text length.
    val bottomThreshold = with(androidx.compose.ui.platform.LocalDensity.current) { 8.dp.toPx() }
    val atBottom by remember {
        derivedStateOf {
            val info = listState.layoutInfo
            val last = info.visibleItemsInfo.lastOrNull()
            last == null || (
                last.index >= info.totalItemsCount - 1 &&
                    last.offset + last.size <= info.viewportEndOffset + bottomThreshold
                )
        }
    }
    LaunchedEffect(listState) {
        snapshotFlow { listState.isScrollInProgress }.collect { scrolling ->
            if (!scrolling) followLatest = atBottom
        }
    }

    val hasActiveTool = messages.any { message ->
        message.toolCalls.any {
            it.status == "pending" || it.status == "running" ||
                it.status == "sleeping" || it.status == "waiting"
        }
    }
    val typing = hostState.awaitingReply && streaming == null && approval == null &&
        error.isBlank() && !hasActiveTool
    val pendingApprovalCallId = approval?.operationId?.substringAfterLast(':').orEmpty()
    val itemCount = messages.size + (if (streaming != null) 1 else 0) + (if (typing) 1 else 0)
    val scrollInProgress = listState.isScrollInProgress
    LaunchedEffect(
        messages.size,
        streaming?.text?.length,
        streaming?.thinking?.length,
        streaming?.toolCalls?.size,
        typing,
        contentRevision,
        followLatest,
        scrollInProgress,
        imeVisible,
    ) {
        if (followLatest && !scrollInProgress && itemCount > 0) {
            listState.scrollToItem(itemCount - 1, Int.MAX_VALUE)
        }
    }
    LaunchedEffect(listState, followLatest, itemCount, imeVisible) {
        snapshotFlow { listState.layoutInfo.viewportEndOffset }
            .distinctUntilChanged()
            .collect {
                if (followLatest && !listState.isScrollInProgress && itemCount > 0) {
                    listState.scrollToItem(itemCount - 1, Int.MAX_VALUE)
                }
            }
    }

    val activeProfile = profiles.firstOrNull { it.id == activeProfileId }
        ?: profiles.firstOrNull { it.enabled }
    val activeModelEntry = activeProfile?.model(activeProfile.selectedModel)
    val currentProviderName = activeProfile?.name.orEmpty()
    val currentRemoteModel = activeProfile?.let {
        catalog?.model(it.preset, it.api, it.selectedModel)
    }
    val modelName = when {
        activeProfile == null -> "未配置模型"
        !activeProfileHasKey -> "未配置模型"
        activeModelEntry != null -> activeModelEntry.displayName
        activeProfile.selectedModel.isNotBlank() -> activeProfile.selectedModel
        else -> "未配置模型"
    }
    val thinkingLevels = currentRemoteModel?.thinkingLevels.orEmpty()
    val effectiveThinking = AgentThinkingLevels.clamp(thinkingLevel, thinkingLevels)
    val topModels = profiles.filter { it.enabled }.flatMap { profile ->
        profile.models.map { model ->
            QhAgentModelItem(
                id = model.id,
                name = model.displayName,
                api = profile.api,
                profileId = profile.id,
                providerName = profile.name,
            )
        }
    }

    fun selectModel(item: QhAgentModelItem) {
        val target = profiles.firstOrNull { it.id == item.profileId } ?: return
        if (!target.models.any { it.id == item.id }) return
        if (!configStore.selectProvider(target.id) ||
            !configStore.selectModel(target.id, item.id)
        ) {
            error = "切换模型失败，请重试"
            return
        }
        val previousProfile = activeProfile
        reloadProfiles()
        error = ""
        if (!activeProfileHasKey) {
            error = "「${target.name}」还没有填写 API Key"
            openPage(AgentSubPage.Settings)
            return
        }
        val restart = previousProfile?.id != target.id ||
            previousProfile?.api != target.api ||
            previousProfile?.baseUrl != target.baseUrl
        if (restart) {
            // Provider, protocol or endpoint changes need a new runtime; model-only switches are
            // applied by the runtime in place.
            connecting = true
            approval = null
            deleteConfirm = null
            host.recreateWebView()
        }
    }

    fun activateProfile(profileId: String): Boolean {
        val previous = profiles.firstOrNull { it.id == activeProfileId }
        if (!configStore.selectProvider(profileId)) return false
        reloadProfiles()
        catalog = null
        catalogError = ""
        error = ""
        if (previous?.id != profileId) {
            connecting = configured
            approval = null
            deleteConfirm = null
            host.recreateWebView()
        }
        return true
    }

    BackHandler(enabled = pageActive && subPage != null) {
        when (subPage) {
            AgentSubPage.Providers -> {
                // Back from an empty provider list closes to the chat; otherwise it returns to settings.
                if (profiles.isEmpty()) closePage() else openPage(AgentSubPage.Settings)
            }
            else -> closePage()
        }
    }

    if (subPage == null) {
        Column(modifier.fillMaxSize()) {
            QhTopAppBar(
            modifier = Modifier.clearFocusOnTap(focusManager, keyboardController),
            title = {
                QhAgentModelMenu(
                    modelName = modelName,
                    providerName = currentProviderName,
                    models = topModels,
                    selectedModelId = activeProfile?.selectedModel.orEmpty(),
                    selectedProfileId = activeProfileId,
                    configured = configured,
                    loading = false,
                    error = "",
                    onOpen = {},
                    onSelect = ::selectModel,
                    onOpenSettings = { openPage(AgentSubPage.Settings) },
                )
            },
            actions = {
                QhIconButton(
                    onClick = {
                        focusManager.clearFocus(force = true)
                        keyboardController?.hide()
                        followLatest = true
                        host.newConversation()
                    },
                    enabled = configured && !connecting,
                ) { QhIcon(Icons.Filled.Add, "新会话") }
                QhMenu(
                    buttonDescription = "更多",
                    sections = listOf(
                        QhMenuSection(
                            options = listOf(
                                QhMenuOption(
                                    "历史记录",
                                    icon = Icons.Filled.List,
                                    enabled = configured,
                                    onClick = { openPage(AgentSubPage.History) },
                                ),
                                QhMenuOption(
                                    "助手设置",
                                    icon = Icons.Filled.Settings,
                                    onClick = { openPage(AgentSubPage.Settings) },
                                ),
                                QhMenuOption(
                                    "自定义提示词管理",
                                    icon = Icons.Filled.Edit,
                                    onClick = { openPage(AgentSubPage.Prompts) },
                                ),
                                QhMenuOption(
                                    "自定义系统提示词",
                                    icon = Icons.Filled.SettingsSuggest,
                                    onClick = { openPage(AgentSubPage.SystemPrompt) },
                                ),
                                QhMenuOption(
                                    "工具管理",
                                    icon = Icons.Filled.Tune,
                                    onClick = { openPage(AgentSubPage.Tools) },
                                ),
                            ),
                        ),
                    ),
                )
            },
        )

        Box(Modifier.weight(1f).fillMaxWidth()) {
            if (messages.isEmpty() && streaming == null && !hostState.awaitingReply) {
                AgentEmptyState(
                    configured = configured,
                    connecting = connecting,
                    prompts = promptItems,
                    onConfigure = { openPage(AgentSubPage.Settings) },
                    onPrompt = { prompt ->
                        draft = if (draft.isBlank()) prompt.content else draft.trimEnd() + "\n" + prompt.content
                        composerFocus.requestFocus()
                        keyboardController?.show()
                    },
                    modifier = Modifier.fillMaxSize().clearFocusOnTap(focusManager, keyboardController),
                )
            } else {
                LazyColumn(
                    state = listState,
                    modifier = Modifier
                        .fillMaxSize()
                        .clearFocusOnTap(focusManager, keyboardController),
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(
                        horizontal = QhSpacing.lg,
                        vertical = QhSpacing.sm,
                    ),
                    verticalArrangement = Arrangement.spacedBy(QhSpacing.md),
                ) {
                    items(messages, key = { it.id }) { message ->
                        AgentMessageRow(
                            message = message,
                            markdown = markdownByMessage[message.id],
                            truncated = message.id in truncatedMessages,
                            selectable = selectionMessageId == message.id,
                            thinkingExpanded = message.id in thinkingExpanded,
                            expandedTools = toolExpanded,
                            pendingApprovalCallId = pendingApprovalCallId,
                            projectNames = projectNames,
                            onToggleThinking = {
                                thinkingExpanded = if (message.id in thinkingExpanded) {
                                    thinkingExpanded - message.id
                                } else {
                                    thinkingExpanded + message.id
                                }
                            },
                            onToggleTool = { callId ->
                                toolExpanded = if (callId in toolExpanded) {
                                    toolExpanded - callId
                                } else {
                                    toolExpanded + callId
                                }
                            },
                            onReopenApproval = {
                                host.lastApproval()?.let { raw ->
                                    runCatching { parseApproval(JSONObject(raw)) }.getOrNull()?.let { approval = it }
                                }
                            },
                            onLongPress = { contextMessage = it },
                            onTap = {
                                if (selectionMessageId == message.id) selectionMessageId = null
                            },
                            onOpenLink = { openExternalLink(context, it) },
                            onOpenTask = { taskId ->
                                focusManager.clearFocus(force = true)
                                keyboardController?.hide()
                                onOpenTask(taskId)
                            },
                        )
                    }
                    streaming?.let { live ->
                        item("streaming") {
                            AgentMessageRow(
                                message = live,
                                markdown = streamingMarkdown,
                                truncated = streamingTruncated,
                                thinkingExpanded = "streaming" in thinkingExpanded,
                                streamingThinking = live.thinking.isNotBlank() && live.text.isBlank(),
                                expandedTools = toolExpanded,
                                pendingApprovalCallId = pendingApprovalCallId,
                                projectNames = projectNames,
                                onToggleThinking = {
                                    thinkingExpanded = if ("streaming" in thinkingExpanded) {
                                        thinkingExpanded - "streaming"
                                    } else {
                                        thinkingExpanded + "streaming"
                                    }
                                },
                                onToggleTool = { callId ->
                                    toolExpanded = if (callId in toolExpanded) {
                                        toolExpanded - callId
                                    } else {
                                        toolExpanded + callId
                                    }
                                },
                                onOpenLink = { openExternalLink(context, it) },
                                onOpenTask = onOpenTask,
                            )
                        }
                    }
                    if (typing) {
                        item("typing") {
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Start) {
                                QhAgentTypingIndicator(Modifier.fillMaxWidth(0.86f))
                            }
                        }
                    }
                }
                if (!followLatest && messages.isNotEmpty()) {
                    BackToLatestButton(
                        modifier = Modifier
                            .align(Alignment.BottomEnd)
                            .padding(end = QhSpacing.xs, bottom = QhSpacing.sm),
                        onClick = {
                            followLatest = true
                            scope.launch {
                                if (itemCount > 0) listState.scrollToItem(itemCount - 1, Int.MAX_VALUE)
                            }
                        },
                    )
                }
            }
        }

        if (connecting && messages.isNotEmpty()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md, vertical = QhSpacing.xxs),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
            ) {
                QhSpinner()
                Text(
                    "正在连接助手",
                    color = Muted,
                    style = MaterialTheme.typography.bodySmall,
                )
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
                            followLatest = true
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
            busy = runStatus != "idle" || hostState.awaitingReply || streaming != null,
            thinkingLabel = "思考·${AgentThinkingLevels.label(effectiveThinking)}",
            onThinkingClick = { thinkingMenuOpen = true },
            focusRequester = composerFocus,
            onSend = {
                error = ""
                selectionMessageId = null
                followLatest = true
                host.send(draft)
                draft = ""
            },
                onStop = {
                    runStatus = "idle"
                    host.stopGeneration()
                },
            )
        }
    }

    // Sub-pages are full-window and replace the main page in composition; the page state is
    // hoisted in AgentPage, so returning restores the conversation unchanged.
    if (subPage == AgentSubPage.History) {
        AgentHistoryPage(
            conversations = conversations,
            loading = historyLoading,
            error = historyError,
            timeText = { AgentTimeFormat.relative(it) },
            onBack = ::closePage,
            onRetry = {
                historyLoading = true
                historyError = ""
                host.requestHistory()
            },
            onOpen = { conversation ->
                host.openConversation(conversation.id)
                followLatest = true
                closePage()
            },
            onRename = { conversation, title ->
                host.renameConversation(conversation.id, title)
            },
            onDelete = { conversation ->
                if (conversation.current) {
                    resetConversationView()
                    closePage()
                }
                host.deleteConversation(conversation.id)
            },
        )
    }

    if (subPage == AgentSubPage.Settings) {
        val profile = profiles.firstOrNull { it.id == activeProfileId }
        if (profile != null) {
            AgentAssistantSettingsPage(
                initial = profile,
                hasApiKey = activeProfileHasKey,
                remoteModels = catalog?.models(profile.preset, profile.api).orEmpty(),
                loading = catalogLoading,
                catalogError = catalogError,
                onBack = ::closePage,
                onOpenProviders = { openPage(AgentSubPage.Providers) },
                onRefresh = { requestRemoteModels() },
                onSave = { updated, apiKey ->
                    val previous = configStore.profile(profile.id)
                    val saved = configStore.updateProvider(
                        profileId = profile.id,
                        name = updated.name,
                        api = updated.api,
                        baseUrl = updated.baseUrl,
                        model = updated.selectedModel,
                        models = updated.models,
                        apiKey = apiKey,
                    )
                    if (saved) {
                        reloadProfiles()
                        configured = activeProfileHasKey
                        error = ""
                        closePage()
                        val restart = previous?.api != updated.api ||
                            previous?.baseUrl != updated.baseUrl ||
                            apiKey.isNotBlank()
                        if (restart) {
                            catalog = null
                            connecting = true
                            approval = null
                            deleteConfirm = null
                            host.recreateWebView()
                        }
                    }
                    saved
                },
            )
        } else {
            QhAssistantPage {
                QhTopAppBar(
                    title = { Text("助手设置", style = MaterialTheme.typography.headlineSmall) },
                    navigationIcon = {
                        QhTextButton(onClick = ::closePage) { Text("取消") }
                    },
                )
                Column(
                    Modifier.fillMaxSize().padding(QhSpacing.xl),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    Text("还没有提供商", style = MaterialTheme.typography.titleMedium, color = Ink)
                    Spacer(Modifier.size(QhSpacing.xs))
                    Text(
                        "先添加一个提供商，再填写接口地址、API Key 和模型。",
                        style = MaterialTheme.typography.bodyMedium,
                        color = Muted,
                    )
                    Spacer(Modifier.size(QhSpacing.md))
                    QhButton(onClick = { openPage(AgentSubPage.Providers) }) { Text("添加提供商") }
                }
            }
        }
    }

    if (subPage == AgentSubPage.Providers) {
        AgentProviderSettingsPage(
            profiles = profiles,
            activeProfileId = activeProfileId,
            onBack = {
                if (profiles.isEmpty()) closePage() else openPage(AgentSubPage.Settings)
            },
            onSelect = { profile ->
                if (activateProfile(profile.id)) {
                    openPage(AgentSubPage.Settings)
                }
            },
            onAdd = { preset, api, name ->
                val added = configStore.addProvider(preset, api, name)
                if (added != null && activateProfile(added.id)) {
                    openPage(AgentSubPage.Settings)
                    null
                } else {
                    "无法添加提供商"
                }
            },
            onToggle = { profile, enabled ->
                if (configStore.setProviderEnabled(profile.id, enabled)) {
                    val wasActive = activeProfileId == profile.id
                    reloadProfiles()
                    if (wasActive && !enabled) {
                        connecting = configured
                        host.recreateWebView()
                    }
                    null
                } else {
                    "至少保留一个启用的提供商"
                }
            },
        )
    }

    if (subPage == AgentSubPage.Prompts) {
        AgentPromptManagerPage(
            prompts = promptItems,
            onBack = ::closePage,
            onCreate = { label, content ->
                val validation = validateAgentPrompt(label, content)
                if (validation != null) {
                    validation
                } else {
                    promptStore.add(label, content)
                    reloadPrompts()
                    null
                }
            },
            onUpdate = { id, label, content ->
                val validation = validateAgentPrompt(label, content)
                if (validation != null) {
                    validation
                } else {
                    promptStore.update(id, label, content)
                    reloadPrompts()
                    null
                }
            },
            onDelete = { id ->
                promptStore.delete(id)
                reloadPrompts()
            },
        )
    }

    if (subPage == AgentSubPage.SystemPrompt) {
        AgentSystemPromptPage(
            initial = systemPrompt,
            onBack = ::closePage,
            onSave = { prompt ->
                val saved = configStore.saveAgentPromptTemplate(prompt)
                if (saved) systemPrompt = prompt
                saved
            },
        )
    }

    if (subPage == AgentSubPage.Tools) {
        AgentToolSettingsPage(
            enabledTools = enabledTools,
            onBack = ::closePage,
            onToggle = { name, checked ->
                val next = if (checked) enabledTools + name else enabledTools - name
                enabledTools = next
                configStore.saveEnabledTools(next)
            },
            onSetAll = { enabled ->
                val next = if (enabled) AgentToolCatalog.names else emptySet()
                enabledTools = next
                configStore.saveEnabledTools(next)
            },
        )
    }

    if (thinkingMenuOpen) {
        val supported = if (thinkingLevels.isEmpty()) {
            AgentThinkingLevels.order
        } else {
            (listOf("off") + thinkingLevels).distinct()
        }
        QhAlertDialog(
            onDismissRequest = { thinkingMenuOpen = false },
            title = { Text("思考程度") },
            text = {
                Column {
                    supported.forEach { level ->
                        AgentThinkingChoiceRow(
                            label = AgentThinkingLevels.label(level),
                            selected = level == effectiveThinking,
                            onClick = {
                                thinkingLevel = level
                                configStore.saveAgentThinkingLevel(level)
                                thinkingMenuOpen = false
                            },
                        )
                    }
                }
            },
            confirmButton = {
                QhTextButton(onClick = { thinkingMenuOpen = false }) { Text("关闭") }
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

    // Approvals only surface while the agent page is active; a background page must not prompt.
    if (pageActive && subPage == null) {
        approval?.let { pending ->
            AgentApprovalSheet(
                approval = pending,
                onAllow = {
                    if (pending.name in setOf(
                            "task_delete", "task_purge",
                            "category_delete", "tag_delete", "filter_delete",
                        )
                    ) {
                        deleteConfirm = pending
                    } else {
                        approve(pending, true)
                    }
                },
                onReject = { approve(pending, false) },
                onDismiss = { approve(pending, false) },
            )
        }

        deleteConfirm?.let { pending ->
            val (title, message, label) = when (pending.name) {
                "task_purge" -> Triple("彻底删除任务？", "彻底删除后无法恢复。", "彻底删除")
                "category_delete" -> Triple(
                    "删除分类？",
                    "仅未使用的分类可以删除；仍有任务使用时会被拒绝，删除后不可恢复。",
                    "删除分类",
                )
                "tag_delete" -> Triple(
                    "删除标签？",
                    "任务上的该标签会被移除，删除后不可恢复。",
                    "删除标签",
                )
                "filter_delete" -> Triple(
                    "删除筛选器？",
                    "保存的筛选条件会被移除。",
                    "删除筛选器",
                )
                else -> Triple("删除任务？", "任务会移到最近删除，可在历史记录中恢复。", "删除")
            }
            QhConfirmDialog(
                title = title,
                message = message,
                confirmLabel = label,
                destructive = true,
                onConfirm = { approve(pending, true) },
                onDismiss = { deleteConfirm = null },
            )
        }
    }
}

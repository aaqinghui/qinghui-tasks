package com.qinghui.tasks

import com.qinghui.tasks.appearance.QhAppearanceScene
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import com.qinghui.tasks.design.QhButton as Button
import com.qinghui.tasks.design.QhCircularProgressIndicator as CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import com.qinghui.tasks.design.QhFilterChip as FilterChip
import com.qinghui.tasks.design.QhFloatingActionButton as FloatingActionButton
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import com.qinghui.tasks.design.QhOutlinedTextField as OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTextButton as TextButton
import com.qinghui.tasks.design.QhTopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.data.ExternalCalendarSubscription
import com.qinghui.tasks.data.ExternalEventOccurrence
import androidx.compose.ui.platform.LocalContext

internal data class ExternalCalendarDraft(
    val kind: String,
    val name: String,
    val url: String,
    val username: String,
    val password: String,
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ExternalCalendarScreen(
    subscriptions: List<ExternalCalendarSubscription>,
    serverConfigured: Boolean,
    syncing: Boolean,
    onBack: () -> Unit,
    onAdd: (ExternalCalendarDraft) -> Unit,
    onDelete: (ExternalCalendarSubscription) -> Unit,
    onRefresh: (ExternalCalendarSubscription) -> Unit,
) = QhAppearanceScene("external") {
    var showAdd by rememberSaveable { mutableStateOf(false) }
    var pendingDelete by remember { mutableStateOf<ExternalCalendarSubscription?>(null) }
    val order = qhOrder("external", listOf("detail", "subscriptions"))
    val card = qhStyle(QhRole.Card)
    Scaffold(
        containerColor = Canvas,
        topBar = {
            QhTopAppBar(
                title = { Text("外部日历订阅", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
                actions = {
                    if (syncing) {
                        CircularProgressIndicator(
                            modifier = Modifier.padding(end = 16.dp).size(20.dp),
                            strokeWidth = 2.dp,
                        )
                    }
                },
            )
        },
        floatingActionButton = {
            if (serverConfigured) {
                FloatingActionButton(onClick = { showAdd = true }) {
                    Icon(Icons.Filled.Add, contentDescription = "添加订阅")
                }
            }
        },
    ) { padding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(padding),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(
                start = 16.dp,
                end = 16.dp,
                top = 12.dp,
                bottom = 96.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            for (slot in order) {
                if (slot == "detail") {
                    item {
                        Surface(
                            color = card.accent?.soft ?: Surface,
                            shape = card.shape(18.dp),
                        ) {
                            Column(Modifier.fillMaxWidth().padding(16.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Filled.CloudSync, contentDescription = null, tint = Blue)
                                    Spacer(Modifier.width(10.dp))
                                    Text("订阅由清辉服务器抓取", fontWeight = FontWeight.SemiBold)
                                }
                                Spacer(Modifier.height(6.dp))
                                Text(
                                    "支持公开的 ICS / WebCal 地址和通用 CalDAV。外部日程只读显示在日历中，不会混入任务、逾期或完成统计。",
                                    color = Ink,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                    }
                } else {
                    if (!serverConfigured) {
                        item {
                            Surface(
                                color = RedSoft,
                                shape = RoundedCornerShape(16.dp),
                            ) {
                                Text(
                                    "请先在“同步与备份”中配置清辉服务器。外部日历凭据和拉取任务都由服务器统一处理。",
                                    modifier = Modifier.padding(16.dp),
                                    color = Ink,
                                )
                            }
                        }
                    } else if (subscriptions.isEmpty()) {
                        item {
                            EmptyExternalCalendars()
                        }
                    }
                    items(subscriptions, key = { it.id }) { subscription ->
                        ExternalCalendarCard(
                            subscription = subscription,
                            syncing = syncing,
                            onRefresh = { onRefresh(subscription) },
                            onDelete = { pendingDelete = subscription },
                        )
                    }
                }
            }
        }
    }
    if (showAdd) {
        AddExternalCalendarDialog(
            saving = syncing,
            onDismiss = { showAdd = false },
            onAdd = {
                showAdd = false
                onAdd(it)
            },
        )
    }
    pendingDelete?.let { subscription ->
        AlertDialog(
            onDismissRequest = { pendingDelete = null },
            title = { Text("删除外部日历订阅？") },
            text = {
                Text("删除“${subscription.name}”及其本机缓存。不会修改远端日历。")
            },
            confirmButton = {
                TextButton(onClick = {
                    pendingDelete = null
                    onDelete(subscription)
                }) { Text("删除", color = HighRed) }
            },
            dismissButton = {
                TextButton(onClick = { pendingDelete = null }) { Text("取消") }
            },
        )
    }
}

@Composable
internal fun ExternalEventDetailDialog(
    event: ExternalEventOccurrence,
    onDismiss: () -> Unit,
) = QhAppearanceScene("external") {
    val context = LocalContext.current
    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Column {
                Text(event.title.ifBlank { "未命名日程" }, fontWeight = FontWeight.SemiBold)
                Text(
                    "外部日历 · 只读",
                    color = Blue,
                    style = MaterialTheme.typography.labelMedium,
                )
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    buildString {
                        append(event.startDate)
                        if (!event.allDay && event.startTime.isNotBlank()) append(" ${event.startTime}")
                        if (event.endDate != event.startDate || (!event.allDay && event.endTime.isNotBlank())) {
                            append(" 至 ")
                            if (event.endDate != event.startDate) append(event.endDate)
                            if (!event.allDay && event.endTime.isNotBlank()) {
                                if (event.endDate != event.startDate) append(" ")
                                append(event.endTime)
                            }
                        } else if (event.allDay) {
                            append(" · 全天")
                        }
                    },
                    fontWeight = FontWeight.Medium,
                )
                if (event.location.isNotBlank()) {
                    Text(event.location, color = MutedStrong)
                }
                if (event.description.isNotBlank()) {
                    Text(event.description, style = MaterialTheme.typography.bodyMedium)
                }
                Text(
                    "来源：${event.sourceName.ifBlank { event.calendarName }}",
                    color = MutedStrong,
                    style = MaterialTheme.typography.bodySmall,
                )
                Text(
                    "外部日程不能在此完成、编辑或设置提醒；如需处理，可复制标题后新建任务。",
                    color = MutedStrong,
                    style = MaterialTheme.typography.labelSmall,
                )
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text("关闭") }
        },
        dismissButton = {
            if (event.url.isNotBlank()) {
                TextButton(onClick = {
                    runCatching {
                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(event.url)))
                    }
                }) { Text("打开来源") }
            }
        },
    )
}

@Composable
private fun ExternalCalendarCard(
    subscription: ExternalCalendarSubscription,
    syncing: Boolean,
    onRefresh: () -> Unit,
    onDelete: () -> Unit,
) {
    Surface(
        color = com.qinghui.tasks.Surface,
        shape = RoundedCornerShape(18.dp),
    ) {
        Column(Modifier.fillMaxWidth().padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(38.dp).clip(RoundedCornerShape(12.dp))
                        .background(runCatching { Color(android.graphics.Color.parseColor(subscription.color)) }.getOrDefault(Blue)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Filled.CalendarMonth, contentDescription = null, tint = Color.White, modifier = Modifier.size(21.dp))
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(subscription.name, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(
                        when (subscription.kind) {
                            "caldav" -> "CalDAV"
                            else -> "ICS / WebCal"
                        },
                        color = MutedStrong,
                        fontSize = 12.sp,
                    )
                }
                IconButton(enabled = !syncing, onClick = onRefresh) {
                    Icon(Icons.Filled.Refresh, contentDescription = "立即刷新")
                }
                IconButton(enabled = !syncing, onClick = onDelete) {
                    Icon(
                        Icons.Filled.DeleteOutline,
                        contentDescription = "删除订阅",
                        tint = HighRed,
                    )
                }
            }
            if (subscription.status == "error") {
                Spacer(Modifier.height(10.dp))
                Text(
                    externalCalendarSubscriptionErrorText(subscription.lastError),
                    color = HighRed,
                    style = MaterialTheme.typography.bodySmall,
                )
            } else if (subscription.calendars.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                subscription.calendars.forEach { calendar ->
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier.size(8.dp).clip(CircleShape)
                                .background(runCatching { Color(android.graphics.Color.parseColor(calendar.color)) }.getOrDefault(Blue)),
                        )
                        Spacer(Modifier.width(9.dp))
                        Text(
                            calendar.name,
                            modifier = Modifier.weight(1f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                        Text(
                            if (calendar.enabled) "只读" else "已隐藏",
                            color = MutedStrong,
                            style = MaterialTheme.typography.labelSmall,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun EmptyExternalCalendars() {
    Surface(
        color = com.qinghui.tasks.Surface,
        shape = RoundedCornerShape(18.dp),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 40.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Icon(
                Icons.Filled.CalendarMonth,
                contentDescription = null,
                tint = Blue,
                modifier = Modifier.size(42.dp),
            )
            Spacer(Modifier.height(12.dp))
            Text("还没有外部日历", fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(4.dp))
            Text(
                "添加公开 ICS 链接，或连接支持 CalDAV 的日历账户。",
                color = MutedStrong,
                style = MaterialTheme.typography.bodySmall,
            )
        }
    }
}

@Composable
private fun AddExternalCalendarDialog(
    saving: Boolean,
    onDismiss: () -> Unit,
    onAdd: (ExternalCalendarDraft) -> Unit,
) {
    var kind by rememberSaveable { mutableStateOf("ics") }
    var name by rememberSaveable { mutableStateOf("") }
    var url by rememberSaveable { mutableStateOf("") }
    var username by rememberSaveable { mutableStateOf("") }
    var password by rememberSaveable { mutableStateOf("") }
    val validUrl = url.trim().let {
        it.startsWith("https://") || it.startsWith("http://") || it.startsWith("webcal://")
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("添加外部日历") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(
                        selected = kind == "ics",
                        onClick = { kind = "ics" },
                        label = { Text("ICS / WebCal") },
                    )
                    FilterChip(
                        selected = kind == "caldav",
                        onClick = { kind = "caldav" },
                        label = { Text("CalDAV") },
                    )
                }
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("显示名称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                OutlinedTextField(
                    value = url,
                    onValueChange = { url = it },
                    label = { Text(if (kind == "caldav") "CalDAV 服务器地址" else "ICS / WebCal 地址") },
                    placeholder = {
                        Text(if (kind == "caldav") "https://dav.example.com" else "https://example.com/calendar.ics")
                    },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                OutlinedTextField(
                    value = username,
                    onValueChange = { username = it },
                    label = { Text(if (kind == "caldav") "用户名" else "用户名（可选）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                OutlinedTextField(
                    value = password,
                    onValueChange = { password = it },
                    label = { Text(if (kind == "caldav") "密码 / 应用专用密码" else "密码（可选）") },
                    singleLine = true,
                    visualTransformation = PasswordVisualTransformation(),
                    modifier = Modifier.fillMaxWidth(),
                )
                Text(
                    "凭据只提交给清辉服务器并加密保存，不会写进任务数据库或日志。",
                    color = MutedStrong,
                    style = MaterialTheme.typography.labelSmall,
                )
            }
        },
        confirmButton = {
            Button(
                enabled = !saving && validUrl &&
                    (kind != "caldav" || username.isNotBlank()),
                onClick = {
                    onAdd(
                        ExternalCalendarDraft(
                            kind = kind,
                            name = name.trim().ifBlank { url.trim().removePrefix("https://").removePrefix("http://").substringBefore('/') },
                            url = url.trim(),
                            username = username.trim(),
                            password = password,
                        ),
                    )
                },
            ) { Text(if (saving) "保存中…" else "保存并同步") }
        },
        dismissButton = {
            TextButton(enabled = !saving, onClick = onDismiss) { Text("取消") }
        },
    )
}

package com.qinghui.tasks

import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.design.QhIcons

internal enum class SystemFilterKind { Category, All, Inbox, Today, Upcoming, Completed }

internal data class SystemTaskFilter(
    val key: String,
    val title: String,
    val kind: SystemFilterKind,
    val category: TaskCategory? = null,
) {
    val shortcut get() = kind == SystemFilterKind.All || kind == SystemFilterKind.Category
}

internal fun systemTaskFilters(categories: List<TaskCategory>): List<SystemTaskFilter> = buildList {
    add(SystemTaskFilter("system:all", "所有任务", SystemFilterKind.All))
    add(SystemTaskFilter("system:inbox", "收集箱", SystemFilterKind.Inbox))
    add(SystemTaskFilter("system:today", "今天", SystemFilterKind.Today))
    add(SystemTaskFilter("system:upcoming", "未来 7 天", SystemFilterKind.Upcoming))
    add(SystemTaskFilter("system:completed", "已完成", SystemFilterKind.Completed))
    categories.filter { it.deletedAt == null }.forEach { category ->
        add(SystemTaskFilter("category:${category.id}", category.name, SystemFilterKind.Category, category))
    }
}

internal fun customTaskFilterKey(id: String) = "custom:$id"


internal val SystemFilterKind.icon get() = when (this) {
    SystemFilterKind.Category, SystemFilterKind.All -> QhIcons.Filled.Tune
    SystemFilterKind.Inbox -> QhIcons.Filled.Inbox
    SystemFilterKind.Today -> QhIcons.Filled.Today
    SystemFilterKind.Upcoming -> QhIcons.AutoMirrored.Filled.EventNote
    SystemFilterKind.Completed -> QhIcons.Filled.CheckCircle
}

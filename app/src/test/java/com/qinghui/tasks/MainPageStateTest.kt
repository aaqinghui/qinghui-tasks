package com.qinghui.tasks

import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import org.junit.Assert.assertEquals
import org.junit.Test

class MainPageStateTest {
    private val work = TaskProject(id = "work", name = "工作", color = "#5479D4")

    @Test
    fun taskPageTitleUsesProjectNameAndTabFallbacks() {
        assertEquals("今天", taskPageTitle(TaskTab.Today, "全部", listOf(work)))
        assertEquals("工作", taskPageTitle(TaskTab.Lists, "work", listOf(work)))
        assertEquals("收集箱", taskPageTitle(TaskTab.Inbox, "全部", listOf(work)))
        assertEquals("所有任务", taskPageTitle(TaskTab.Lists, "全部", listOf(work)))
        assertEquals("生活", taskPageTitle(TaskTab.Lists, "全部", listOf(work), "生活"))
    }

    @Test
    fun calendarStepKeepsMonthDayAndMovesByViewRange() {
        assertEquals("2025-02-28", calendarStep("2025-01-31", CalendarViewMode.Month, 1))
        assertEquals("2026-11-20", calendarStep("2026-11-17", CalendarViewMode.ThreeDay, 1))
        assertEquals("2026-11-24", calendarStep("2026-11-17", CalendarViewMode.Week, 1))
    }

    @Test
    fun kanbanStatusPrefersProjectOverride() {
        val global = TaskKanbanStatus(id = "doing", name = "进行中", color = "#5479D4", sort = 0)
        val project = global.copy(projectId = "work", name = "开发中")
        assertEquals("开发中", kanbanStatusLabel("doing", listOf(global, project), "work"))
        assertEquals("进行中", kanbanStatusLabel("doing", listOf(global, project), "other"))
    }
}

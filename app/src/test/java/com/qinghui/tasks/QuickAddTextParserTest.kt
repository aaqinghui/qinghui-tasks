package com.qinghui.tasks

import com.qinghui.tasks.data.TaskPriority
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class QuickAddTextParserTest {
    private val today = LocalDate.of(2026, 11, 13)

    @Test
    fun parsesRelativeDateChineseTimeAndTitle() {
        val parsed = QuickAddTextParser.parse("明天下午三点交周报", today)

        assertEquals("交周报", parsed.title)
        assertEquals("2026-11-14", parsed.dueDate)
        assertEquals("15:00", parsed.reminderTime)
    }

    @Test
    fun usesEveningPeriodForTonight() {
        val parsed = QuickAddTextParser.parse("今晚8点健身", today)

        assertEquals("健身", parsed.title)
        assertEquals("2026-11-13", parsed.dueDate)
        assertEquals("20:00", parsed.reminderTime)
    }

    @Test
    fun parsesNextWeekdayAndClockTime() {
        val parsed = QuickAddTextParser.parse("下周一10:00例会", today)

        assertEquals("例会", parsed.title)
        assertEquals("2026-11-16", parsed.dueDate)
        assertEquals("10:00", parsed.reminderTime)
    }

    @Test
    fun extractsPriorityTagsAndProject() {
        val parsed = QuickAddTextParser.parse("明天交周报 #工作 #周报 @公司 !高", today)

        assertEquals("交周报", parsed.title)
        assertEquals("2026-11-14", parsed.dueDate)
        assertEquals(TaskPriority.HIGH, parsed.priority)
        assertEquals(listOf("工作", "周报"), parsed.tagNames)
        assertEquals("公司", parsed.projectName)
    }

    @Test
    fun subtractsAdvanceReminderFromDueTime() {
        val parsed = QuickAddTextParser.parse("明天下午3点开会 提前30分钟", today)

        assertEquals("开会", parsed.title)
        assertEquals("2026-11-14", parsed.dueDate)
        assertEquals("15:00", parsed.dueTime)
        assertEquals("14:30", parsed.reminderTime)
    }

    @Test
    fun parsesExplicitYearAndMonthEnd() {
        val explicit = QuickAddTextParser.parse("2027年1月2日年度复盘", today)
        val monthEnd = QuickAddTextParser.parse("月底归档", today)

        assertEquals("2027-01-02", explicit.dueDate)
        assertEquals("年度复盘", explicit.title)
        assertEquals("2026-11-30", monthEnd.dueDate)
        assertEquals("归档", monthEnd.title)
    }

    @Test
    fun parsesNextMonthDate() {
        val parsed = QuickAddTextParser.parse("下个月15号续费", today)

        assertEquals("2026-12-15", parsed.dueDate)
        assertEquals("续费", parsed.title)
    }

    @Test
    fun doesNotTreatOrdinaryNumbersAsTime() {
        val parsed = QuickAddTextParser.parse("整理版本2的发布说明", today)

        assertEquals("整理版本2的发布说明", parsed.title)
        assertNull(parsed.dueDate)
        assertNull(parsed.reminderTime)
    }

    @Test
    fun supportsWeekendsAndRelativeDays() {
        val weekend = QuickAddTextParser.parse("周末整理房间", today)
        val relative = QuickAddTextParser.parse("5天后提交材料", today)

        assertEquals("2026-11-15", weekend.dueDate)
        assertEquals("2026-11-18", relative.dueDate)
        assertTrue(weekend.title.contains("整理房间"))
    }
}

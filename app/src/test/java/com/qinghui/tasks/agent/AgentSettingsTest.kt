package com.qinghui.tasks.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentSettingsTest {
    @Test
    fun promptTemplateAcceptsKnownVariables() {
        assertNull(AgentPromptTemplate.validate("先给结论，时间 {{time}}，今天 {{date}}。"))
        assertNull(AgentPromptTemplate.validate("{{datetime}} {{timezone}} {{weekday}}"))
        assertNull(AgentPromptTemplate.validate(""))
    }

    @Test
    fun promptTemplateRejectsUnknownVariables() {
        val error = AgentPromptTemplate.validate("{{time}} {{foo}} {{bar}}")
        assertNotNull(error)
        assertTrue(error!!.contains("{{foo}}"))
        assertTrue(error.contains("{{bar}}"))
    }

    @Test
    fun promptTemplateRejectsUnclosedMacro() {
        assertNotNull(AgentPromptTemplate.validate("时间 {{time"))
    }

    @Test
    fun promptTemplateEnforcesLengthLimit() {
        assertNull(AgentPromptTemplate.validate("字".repeat(AgentPromptTemplate.MAX_LENGTH)))
        assertNotNull(AgentPromptTemplate.validate("字".repeat(AgentPromptTemplate.MAX_LENGTH + 1)))
    }

    @Test
    fun toolCatalogMatchesRuntimeToolSet() {
        assertEquals(
            setOf(
                "metadata_list",
                "task_list",
                "task_get",
                "task_create",
                "task_update",
                "task_complete",
                "task_move",
                "task_delete",
            ),
            AgentToolCatalog.names,
        )
        assertEquals(AgentToolCatalog.tools.size, AgentToolCatalog.names.size)
    }

    @Test
    fun toolCatalogMarksWriteTools() {
        assertTrue(AgentToolCatalog.isWrite("task_create"))
        assertTrue(AgentToolCatalog.isWrite("task_delete"))
        assertTrue(!AgentToolCatalog.isWrite("task_list"))
        assertTrue(!AgentToolCatalog.isWrite("metadata_list"))
        assertTrue(!AgentToolCatalog.isKnown("task_archive"))
    }
}

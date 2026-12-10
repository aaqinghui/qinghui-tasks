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
        assertNull(AgentPromptTemplate.validate("{{ time }}"))
        assertNull(AgentPromptTemplate.validate(""))
    }

    @Test
    fun promptTemplateRejectsUnknownVariables() {
        val error = AgentPromptTemplate.validate("{{time}} {{foo}} {{bar}}")
        assertNotNull(error)
        assertTrue(error!!.contains("{{foo}}"))
        assertNotNull(AgentPromptTemplate.validate("{{bar}}"))
        assertNotNull(AgentPromptTemplate.validate("{{时间}}"))
        assertNotNull(AgentPromptTemplate.validate("{{}}"))
    }

    @Test
    fun promptTemplateRejectsUnclosedMacro() {
        assertNotNull(AgentPromptTemplate.validate("时间 {{time"))
        assertNotNull(AgentPromptTemplate.validate("前缀 {{oops 现在 {{time}}"))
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
                "current_time",
                "metadata_list",
                "task_list",
                "task_get",
                "task_create",
                "task_update",
                "task_complete",
                "task_move",
                "task_delete",
                "task_restore",
                "task_purge",
                "task_batch_reschedule",
                "task_batch_move",
                "project_create",
                "project_update",
                "category_create",
                "category_update",
                "category_delete",
                "tag_create",
                "tag_update",
                "tag_delete",
                "filter_create",
                "filter_update",
                "filter_delete",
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
        assertTrue(!AgentToolCatalog.isWrite("current_time"))
        assertTrue(!AgentToolCatalog.isKnown("task_archive"))
    }

    @Test
    fun newToolsDefaultOnForExistingSelections() {
        val oldTools = setOf("task_list", "task_get")
        val introduced = AgentToolCatalog.tools
            .filter { it.sinceVersion > 0 }
            .map { it.name }
            .toSet()
        assertTrue(AgentToolCatalog.upgradeEnabled(oldTools, 0).containsAll(oldTools + introduced))
        val all = AgentToolCatalog.names
        assertEquals(all, AgentToolCatalog.upgradeEnabled(all, 0))
        assertEquals(emptySet<String>(), AgentToolCatalog.upgradeEnabled(emptySet(), 0, addNewTools = false))
        assertEquals(emptySet<String>(), AgentToolCatalog.upgradeEnabled(emptySet(), AgentToolCatalog.VERSION))
        assertEquals(
            oldTools,
            AgentToolCatalog.upgradeEnabled(oldTools, AgentToolCatalog.VERSION),
        )
    }

    @Test
    fun introducedAfterUsesTheToolIntroductionVersion() {
        val secondWave = AgentToolCatalog.tools.filter { it.sinceVersion == 2 }.map { it.name }.toSet()
        assertEquals(secondWave, AgentToolCatalog.introducedAfter(1).toSet())
        assertEquals(setOf("current_time"), AgentToolCatalog.introducedAfter(0).toSet() - secondWave)
        assertTrue(AgentToolCatalog.upgradeEnabled(emptySet(), 1).containsAll(secondWave))
        assertTrue(AgentToolCatalog.upgradeEnabled(emptySet(), 2).isEmpty())
    }

    @Test
    fun secondWaveToolsPinTheirCatalogVersion() {
        val since = AgentToolCatalog.tools.associate { it.name to it.sinceVersion }
        assertEquals(1, since["current_time"])
        assertEquals(2, since["task_restore"])
        assertEquals(2, since["filter_delete"])
        assertEquals(setOf(0, 1, 2), since.values.toSet())
    }

    @Test
    fun enabledToolParsingDistinguishesMissingAndEmpty() {
        assertEquals(AgentToolCatalog.names, AgentToolCatalog.parseEnabled(null, false))
        assertEquals(emptySet<String>(), AgentToolCatalog.parseEnabled("", true))
        assertEquals(emptySet<String>(), AgentToolCatalog.parseEnabled("[]", true))
        assertEquals(
            setOf("task_list", "task_get"),
            AgentToolCatalog.parseEnabled("[\"task_list\",\"task_get\",\"unknown\"]", true),
        )
        assertEquals(
            setOf("task_list", "task_get"),
            AgentToolCatalog.parseEnabled("task_list, task_get, unknown", true),
        )
    }
}

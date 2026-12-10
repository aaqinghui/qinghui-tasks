package com.qinghui.tasks.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MetadataDaoSemanticsTest {
    private fun seededDao(): InMemoryMetadataDao = InMemoryMetadataDao().also {
        MetadataBootstrap.initialize(it) { MetadataPrefsSnapshot() }
    }

    @Test
    fun projectsRoundTripWithTagsAndSavedMarker() {
        val dao = seededDao()
        val project = TaskProject(
            id = "p1",
            name = "工作",
            color = "#111111",
            sort = 10,
            folderId = "f1",
            tags = listOf(ProjectTag("t1", "紧急", "#FF0000")),
            modifiedAt = 99L,
            archived = true,
        )

        dao.saveProjects(listOf(project))

        assertTrue(dao.projectsSaved())
        assertEquals(project, dao.projects().first { it.id == "p1" })
    }

    @Test
    fun categorySaveMarksDirtyAndSyncClearsPendingFlag() {
        val dao = seededDao()
        val category = TaskCategory("c1", "工作", "#E74C3C", "🎯", updatedAt = 5)

        dao.saveCategories(listOf(category), markDirty = true)

        assertTrue(dao.categoriesSaved())
        assertTrue(dao.categoriesPending())
        assertEquals(listOf(category), dao.categories())

        dao.markCategoriesSynced()

        assertFalse(dao.categoriesPending())
        assertEquals(listOf(category), dao.categories())
    }

    @Test
    fun filterTombstoneIsPersistedAndPendingFlagTracksSync() {
        val dao = seededDao()
        val filter = SavedTaskFilter(
            id = "f1",
            name = "生活",
            criteria = TaskFilterCriteria(priority = "high"),
            updatedAt = 100L,
            version = 2L,
        )

        dao.saveSavedFilters(listOf(filter), markDirty = true)
        assertTrue(dao.filtersSaved())
        assertTrue(dao.filtersPending())

        dao.saveSavedFilters(listOf(filter.tombstone(now = 200L)), markDirty = true)
        val stored = dao.savedFilters().single()
        assertTrue(stored.deleted)
        assertEquals(3L, stored.version)
        assertEquals(200L, stored.updatedAt)

        dao.markFiltersSynced()
        assertFalse(dao.filtersPending())
    }

    @Test
    fun hiddenFilterKeysRoundTrip() {
        val dao = seededDao()

        dao.setHiddenFilterKeys(setOf("system:today", "custom:f1"))

        assertEquals(setOf("system:today", "custom:f1"), dao.hiddenFilterKeys())
    }

    @Test
    fun defineSavedFilterIncrementsVersionAndRejectsStaleCopies() {
        val current = SavedTaskFilter(
            id = "f1",
            name = "生活",
            criteria = TaskFilterCriteria(priority = "high"),
            updatedAt = 10L,
            version = 1L,
        )

        val edited = requireNotNull(
            defineSavedFilter(
                listOf(current),
                current,
                " 本周生活 ",
                current.criteria.copy(priority = "low"),
                now = 20L,
            ),
        )
        assertEquals("本周生活", edited.name)
        assertEquals(2L, edited.version)
        assertEquals(20L, edited.updatedAt)
        assertEquals("low", edited.criteria.priority)

        assertNull(
            defineSavedFilter(listOf(current), current.copy(name = "旧副本"), "旧编辑", current.criteria, now = 30L),
        )
    }
}

class SavedFilterIdentityTest {
    @Test
    fun createUsesProvidedAgentId() {
        val filter = defineSavedFilter(
            rows = emptyList(),
            original = null,
            name = "高优先级",
            criteria = TaskFilterCriteria(),
            id = "filter_agent_fixed",
        )
        assertEquals("filter_agent_fixed", filter?.id)
    }

    @Test
    fun createGeneratesIdWhenNotProvided() {
        val filter = defineSavedFilter(
            rows = emptyList(),
            original = null,
            name = "高优先级",
            criteria = TaskFilterCriteria(),
        )
        assertTrue(filter?.id?.startsWith("filter_") == true)
        assertTrue(filter?.id != "filter_agent_fixed")
    }
}

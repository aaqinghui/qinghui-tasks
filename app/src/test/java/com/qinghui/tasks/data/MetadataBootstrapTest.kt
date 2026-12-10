package com.qinghui.tasks.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MetadataBootstrapTest {
    @Test
    fun emptyPreferencesSeedsDefaultsWithoutSavedMarkers() {
        val dao = InMemoryMetadataDao()
        MetadataBootstrap.initialize(dao) { MetadataPrefsSnapshot() }

        assertTrue(dao.migrationApplied())
        assertEquals(listOf("inbox"), dao.projects().map { it.id })
        assertEquals(TaskCategory.defaultCategories, dao.categories())
        assertEquals(TaskKanbanStatus.defaultStatuses, dao.kanbanStatuses())
        assertTrue(dao.folders().isEmpty())
        assertTrue(dao.savedFilters().isEmpty())
        assertFalse(dao.projectsSaved())
        assertFalse(dao.categoriesSaved())
        assertFalse(dao.kanbanStatusesSaved())
        assertFalse(dao.foldersSaved())
        assertFalse(dao.filtersSaved())
        assertFalse(dao.categoriesPending())
        assertFalse(dao.filtersPending())
    }

    @Test
    fun validPreferencesBackfillEveryDomainAndKeepPendingFlags() {
        val dao = InMemoryMetadataDao()
        MetadataBootstrap.initialize(dao) {
            MetadataPrefsSnapshot(
                projectsJson = """
                    [{"id":"p1","name":"工作清单","color":"#111111","sort":10,"folderId":"f1",
                      "tags":[{"id":"t1","name":"紧急","color":"#FF0000"}],"modifiedAt":123,"archived":true}]
                """.trimIndent(),
                projectsPresent = true,
                categoriesJson = """
                    [{"id":"c1","name":"工作","color":"#E74C3C","icon":"🎯","updatedAt":5,"deletedAt":null},
                     {"id":"c2","name":"旧分类","color":"#000000","updatedAt":6,"deletedAt":7}]
                """.trimIndent(),
                categoriesPresent = true,
                categoriesPending = true,
                kanbanStatusesJson = """
                    [{"id":"doing","name":"进行中","color":"#E74C3C","icon":"⏳","isFixed":true,"sort":0,"projectId":"p1"}]
                """.trimIndent(),
                kanbanStatusesPresent = true,
                foldersJson = """
                    [{"id":"f1","name":"文件夹","sort":1,"parentId":"","icon":"📂","collapsed":true}]
                """.trimIndent(),
                foldersPresent = true,
                filtersJson = """
                    [{"id":"flt1","name":"高优先级","criteria":{"projectId":"p1","categoryId":"全部",
                      "tagId":"全部","priority":"high","dateScope":"Today","includeCompleted":true},
                      "updatedAt":9,"version":3,"deleted":false},
                     {"id":"flt2","name":"已删除","criteria":{},"updatedAt":10,"version":2,"deleted":true}]
                """.trimIndent(),
                filtersPresent = true,
                filtersPending = true,
                hiddenFilterKeys = setOf("system:today"),
            )
        }

        val project = dao.projects().first { it.id == "p1" }
        assertEquals("工作清单", project.name)
        assertEquals(10, project.sort)
        assertEquals("f1", project.folderId)
        assertEquals(listOf(ProjectTag("t1", "紧急", "#FF0000")), project.tags)
        assertEquals(123L, project.modifiedAt)
        assertTrue(project.archived)
        assertTrue(dao.projects().any { it.id == "inbox" })

        assertEquals(2, dao.categories().size)
        assertEquals(7L, dao.categories().first { it.id == "c2" }.deletedAt)

        assertEquals(1, dao.kanbanStatuses().size)
        assertEquals("p1", dao.kanbanStatuses().single().projectId)

        assertEquals(1, dao.folders().size)
        assertTrue(dao.folders().single().collapsed)

        val filters = dao.savedFilters()
        assertEquals(2, filters.size)
        assertEquals("high", filters.first { it.id == "flt1" }.criteria.priority)
        assertEquals(3L, filters.first { it.id == "flt1" }.version)
        assertTrue(filters.first { it.id == "flt2" }.deleted)

        assertTrue(dao.projectsSaved())
        assertTrue(dao.categoriesSaved())
        assertTrue(dao.kanbanStatusesSaved())
        assertTrue(dao.foldersSaved())
        assertTrue(dao.filtersSaved())
        assertTrue(dao.categoriesPending())
        assertTrue(dao.filtersPending())
        assertEquals(setOf("system:today"), dao.hiddenFilterKeys())
    }

    @Test
    fun corruptedJsonFallsBackWithoutCrashingAndKeepsSavedMarkers() {
        val dao = InMemoryMetadataDao()
        MetadataBootstrap.initialize(dao) {
            MetadataPrefsSnapshot(
                projectsJson = "{not-json",
                projectsPresent = true,
                categoriesJson = "[1,2,3",
                categoriesPresent = true,
                kanbanStatusesJson = "null",
                kanbanStatusesPresent = true,
                foldersJson = "{}",
                foldersPresent = true,
                filtersJson = "broken",
                filtersPresent = true,
            )
        }

        assertEquals(listOf("inbox"), dao.projects().map { it.id })
        assertEquals(TaskCategory.defaultCategories, dao.categories())
        assertEquals(TaskKanbanStatus.defaultStatuses, dao.kanbanStatuses())
        assertTrue(dao.folders().isEmpty())
        assertTrue(dao.savedFilters().isEmpty())
        assertTrue(dao.projectsSaved())
        assertTrue(dao.categoriesSaved())
    }

    @Test
    fun migrationRunsOnlyOnceAndIsIdempotent() {
        val dao = InMemoryMetadataDao()
        val snapshot = MetadataPrefsSnapshot(
            projectsJson = """[{"id":"p1","name":"清单"}]""",
            projectsPresent = true,
        )
        MetadataBootstrap.initialize(dao) { snapshot }
        val custom = TaskProject("p1", "改名后", "#000000")
        dao.saveProjects(listOf(custom))

        MetadataBootstrap.initialize(dao) { MetadataPrefsSnapshot() }

        assertTrue(dao.migrationApplied())
        assertEquals(listOf(custom), dao.projects().filter { it.id != "inbox" })
        assertEquals(1, dao.projects().count { it.id == "p1" })
    }

    @Test
    fun missingProjectFieldsUseLegacyDefaults() {
        val parsed = MetadataBootstrap.parseProjectsJson("""[{"id":"p1"}]""")

        assertEquals(2, parsed.size)
        val project = parsed.first { it.id == "p1" }
        assertEquals("p1", project.name)
        assertEquals("#5479D4", project.color)
        assertEquals(0, project.sort)
        assertEquals("", project.folderId)
        assertTrue(project.tags.isEmpty())
        assertEquals(0L, project.modifiedAt)
        assertFalse(project.archived)
        assertEquals("inbox", parsed.last().id)
    }
}

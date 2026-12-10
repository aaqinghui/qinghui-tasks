package com.qinghui.tasks.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentPromptStoreTest {
    private class FakePreferences : AgentStringPreferences {
        val values = linkedMapOf<String, String>()

        override fun getString(key: String): String? = values[key]

        override fun contains(key: String): Boolean = values.containsKey(key)

        override fun putString(key: String, value: String) {
            values[key] = value
        }
    }

    @Test
    fun firstListSeedsFourUniversalDefaultsOnlyOnce() {
        val preferences = FakePreferences()
        val store = AgentPromptStore(preferences) { 1_000L }

        val first = store.list()
        assertEquals(4, first.size)
        assertEquals(
            listOf("今天未完成", "规划今天", "本周回顾", "添加提醒"),
            first.map { it.label },
        )
        assertEquals(
            listOf(
                "今天还有哪些任务没完成？",
                "帮我规划今天最重要的三件事",
                "这周完成了哪些任务？",
                "明天上午十点提醒我开会",
            ),
            first.map { it.content },
        )
        assertEquals(
            listOf("seed-today-incomplete", "seed-plan-three", "seed-week-done", "seed-remind-meeting"),
            first.map { it.id },
        )
        assertEquals(1_000L, first[0].createdAt)
        assertEquals(1_000L, first[0].updatedAt)
        assertEquals("1", preferences.values["seeded"])

        val second = store.list()
        assertEquals(first, second)
    }

    @Test
    fun deletedLibraryStaysEmptyAcrossInstances() {
        val preferences = FakePreferences()
        val store = AgentPromptStore(preferences) { 2_000L }
        store.list().forEach { assertTrue(store.delete(it.id)) }

        assertTrue(store.list().isEmpty())
        val reopened = AgentPromptStore(preferences) { 3_000L }
        assertTrue(reopened.list().isEmpty())
    }

    @Test
    fun addUpdateAndDeleteKeepCreationOrder() {
        var now = 10_000L
        val store = AgentPromptStore(FakePreferences()) { now }
        val seeded = store.list()

        val added = requireNotNull(store.add("  新提示词  ", "  新内容  "))
        assertEquals("新提示词", added.label)
        assertEquals("新内容", added.content)
        assertEquals(10_000L, added.createdAt)
        assertEquals(10_000L, added.updatedAt)

        val withAdded = store.list()
        assertEquals(5, withAdded.size)
        assertEquals(seeded.map { it.id }, withAdded.take(4).map { it.id })
        assertEquals(added.id, withAdded.last().id)

        now = 20_000L
        assertTrue(store.update(added.id, "改过的标签", "改过的内容"))
        val updated = store.list().first { it.id == added.id }
        assertEquals("改过的标签", updated.label)
        assertEquals("改过的内容", updated.content)
        assertEquals(10_000L, updated.createdAt)
        assertEquals(20_000L, updated.updatedAt)
        assertFalse(store.update("missing-id", "标签", "内容"))

        assertTrue(store.delete(added.id))
        assertEquals(seeded, store.list())
        assertFalse(store.delete(added.id))
    }

    @Test
    fun validationEnforcesLabelAndContentLimits() {
        val store = AgentPromptStore(FakePreferences()) { 1_000L }

        assertEquals("标签不能为空", store.validate("   ", "内容"))
        assertEquals("标签不能超过 20 个字符", store.validate("字".repeat(21), "内容"))
        assertNull(store.validate("字".repeat(20), "内容"))
        assertEquals("内容不能为空", store.validate("标签", " \n "))
        assertEquals("内容不能超过 2000 个字符", store.validate("标签", "字".repeat(2001)))
        assertNull(store.validate("标签", "字".repeat(2000)))

        assertNull(store.add("", "内容"))
        assertNull(store.add("标签", "字".repeat(2001)))
        assertTrue(store.list().size == 4)
    }

    @Test
    fun malformedStoredJsonFallsBackToSeeds() {
        val preferences = FakePreferences()
        preferences.values["prompts"] = "not-json"
        val store = AgentPromptStore(preferences) { 5_000L }

        assertEquals(4, store.list().size)
        assertEquals("1", preferences.values["seeded"])
    }

    @Test
    fun legacySeedsAreReplacedButCustomPromptsStay() {
        val preferences = FakePreferences()
        preferences.values["seeded"] = "1"
        preferences.values["prompts"] = org.json.JSONArray(
            listOf(
                mapOf("id" to "seed-weekly-report", "label" to "交周报", "content" to "明天下午三点提醒我交周报"),
                mapOf("id" to "seed-move-task", "label" to "移动任务", "content" to "把「整理书桌」移到生活清单"),
                mapOf("id" to "mine", "label" to "我的", "content" to "我的内容"),
            ).map { org.json.JSONObject(it) },
        ).toString()
        val store = AgentPromptStore(preferences) { 7_000L }

        val prompts = store.list()
        assertEquals(5, prompts.size)
        assertEquals("我的", prompts.last().label)
        assertTrue(prompts.none { it.id == "seed-weekly-report" || it.id == "seed-move-task" })
        assertTrue(prompts.any { it.id == "seed-today-incomplete" })
    }

    @Test
    fun editedLegacySeedKeepsUserContent() {
        val preferences = FakePreferences()
        preferences.values["seeded"] = "1"
        preferences.values["prompts"] = org.json.JSONArray(
            listOf(
                mapOf("id" to "seed-weekly-report", "label" to "我的周报", "content" to "改过的内容"),
                mapOf("id" to "seed-move-task", "label" to "移动任务", "content" to "把「整理书桌」移到生活清单"),
            ).map { org.json.JSONObject(it) },
        ).toString()
        val store = AgentPromptStore(preferences) { 8_000L }

        val prompts = store.list()
        assertTrue(prompts.any { it.label == "我的周报" && it.content == "改过的内容" })
        assertTrue(prompts.none { it.id == "seed-move-task" })
        assertTrue(prompts.any { it.id == "seed-today-incomplete" })
    }

    @Test
    fun seededMarkerSuppressesSeedingEvenWithMalformedJson() {
        val preferences = FakePreferences()
        preferences.values["seeded"] = "1"
        preferences.values["prompts"] = "not-json"
        val store = AgentPromptStore(preferences) { 6_000L }

        assertTrue(store.list().isEmpty())
    }
}

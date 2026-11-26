package com.qinghui.tasks

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TaskRepeatAndReminderTest {
    @Test
    fun repeatLabelUsesEnabledRuleAndEnding() {
        val raw = JSONObject()
            .put("enabled", true)
            .put("type", "weekly")
            .put("interval", 2)
            .put("weekDays", JSONArray().put(1).put(3))
            .put("endType", "count")
            .put("endCount", 5)
            .toString()

        assertEquals("每 2 周 周一、周三，共 5 次", repeatRuleLabel(raw))
        assertEquals("不重复", repeatRuleLabel(""))
    }

    @Test
    fun simpleRepeatConfigKeepsEndingDefaultsAndRemovesOldRuleKeys() {
        val config = JSONObject(
            simpleRepeatConfig(
                type = "monthly",
                date = "2026-11-17",
                previousJson = JSONObject()
                    .put("enabled", true)
                    .put("type", "weekly")
                    .put("weekDays", JSONArray().put(1))
                    .put("endDate", "2026-12-01")
                    .toString(),
            ),
        )

        assertTrue(config.getBoolean("enabled"))
        assertEquals("monthly", config.getString("type"))
        assertEquals(17, config.getJSONArray("monthDays").getInt(0))
        assertEquals("never", config.getString("endType"))
        assertTrue(!config.has("weekDays"))
        assertTrue(!config.has("endDate"))
    }

    @Test
    fun reminderListSupportsStringsAndLegacyObjects() {
        val raw = JSONArray()
            .put("08:30")
            .put(JSONObject().put("time", "09:15"))
            .toString()

        assertEquals(listOf("08:30", "09:15"), reminderTimeLabels(raw))
        assertEquals(listOf("08:30", "09:15"), reminderTimeLabels(appendReminderTime(raw, "09:15")))
        assertEquals(listOf("08:30"), reminderTimeLabels(removeReminderTimeAt(raw, 1)))
    }

    @Test
    fun editingThePrimaryReminderKeepsUnknownEntriesAndAdditionalReminders() {
        val raw = """[{"kind":"separate"},{"time":"08:30","source":"legacy"},"09:40"]"""
        assertEquals(raw, replacePrimaryReminderTime(raw, "08:30"))
        val changed = replacePrimaryReminderTime(raw, "07:15")
        val entries = JSONArray(changed)
        assertEquals("legacy", entries.getJSONObject(1).getString("source"))
        assertEquals(listOf("07:15", "09:40"), reminderTimeLabels(changed))
        assertEquals(listOf("09:40"), reminderTimeLabels(replacePrimaryReminderTime(changed, "")))
        assertEquals("separate", JSONArray(removeReminderTimeAt(changed, 1)).getJSONObject(0).getString("kind"))
        assertEquals(listOf("07:15"), reminderTimeLabels(removeReminderTimeAt(changed, 1)))
    }
}

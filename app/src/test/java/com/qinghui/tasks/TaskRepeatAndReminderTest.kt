package com.qinghui.tasks

import com.qinghui.tasks.data.LunarCalendar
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
    fun repeatLabelRendersYearlyLunarRules() {
        val yearly = JSONObject()
            .put("enabled", true)
            .put("type", "yearly_lunar")
            .put("interval", 1)
            .put("lunarMonth", 11)
            .put("lunarDay", 5)
            .put("lunarLeap", false)
            .toString()
        assertEquals("每年农历十一月初五", repeatRuleLabel(yearly))

        val everyTwoYears = JSONObject(yearly).put("interval", 2)
        assertEquals("每 2 年农历十一月初五", repeatRuleLabel(everyTwoYears.toString()))

        val leap = JSONObject(yearly)
            .put("lunarMonth", 2)
            .put("lunarDay", 1)
            .put("lunarLeap", true)
        assertEquals("每年农历闰二月初一", repeatRuleLabel(leap.toString()))
    }

    @Test
    fun simpleRepeatConfigStoresLunarAnchorWithoutGregorianKeys() {
        val previous = JSONObject()
            .put("enabled", true)
            .put("type", "yearly")
            .put("months", JSONArray().put(12))
            .put("monthDays", JSONArray().put(13))
            .toString()

        val config = JSONObject(simpleRepeatConfig("yearly_lunar", "2026-12-13", previous))

        assertEquals("yearly_lunar", config.getString("type"))
        assertEquals(11, config.getInt("lunarMonth"))
        assertEquals(5, config.getInt("lunarDay"))
        assertTrue(!config.getBoolean("lunarLeap"))
        assertTrue(!config.has("months"))
        assertTrue(!config.has("monthDays"))
    }

    @Test
    fun simpleRepeatConfigRemovesStaleLunarKeysWhenSwitchingTypes() {
        val lunar = JSONObject()
            .put("enabled", true)
            .put("type", "yearly_lunar")
            .put("lunarMonth", 11)
            .put("lunarDay", 5)
            .put("lunarLeap", false)
            .toString()

        val config = JSONObject(simpleRepeatConfig("monthly", "2026-12-13", lunar))

        assertEquals("monthly", config.getString("type"))
        assertTrue(!config.has("lunarMonth"))
        assertTrue(!config.has("lunarDay"))
        assertTrue(!config.has("lunarLeap"))
    }

    @Test
    fun syncsYearlyAnchorsWhenTheTaskDateChanges() {
        val solar = simpleRepeatConfig("yearly", "2026-12-13", "")
        val solarSynced = JSONObject(syncRepeatDateAnchor(solar, "2027-01-05"))
        assertEquals(1, solarSynced.getJSONArray("months").getInt(0))
        assertEquals(5, solarSynced.getJSONArray("monthDays").getInt(0))

        val lunar = simpleRepeatConfig("yearly_lunar", "2026-12-13", "")
        val lunarSynced = JSONObject(syncRepeatDateAnchor(lunar, "2027-01-15"))
        val expected = LunarCalendar.fromSolar(java.time.LocalDate.of(2027, 1, 15))!!
        assertEquals(expected.month, lunarSynced.getInt("lunarMonth"))
        assertEquals(expected.day, lunarSynced.getInt("lunarDay"))
        assertEquals(expected.isLeapMonth, lunarSynced.getBoolean("lunarLeap"))

        val monthly = simpleRepeatConfig("monthly", "2026-12-13", "")
        assertEquals(monthly, syncRepeatDateAnchor(monthly, "2027-01-15"))
    }

    @Test
    fun validatesAgentLunarRepeatAgainstTheTaskDate() {
        val valid = mapOf<String, Any?>(
            "enabled" to true,
            "type" to "yearly_lunar",
            "lunarMonth" to 11.0,
            "lunarDay" to 5.0,
            "lunarLeap" to false,
        )
        assertEquals(null, validateLunarRepeat(valid, "2026-12-13"))
        assertTrue(validateLunarRepeat(valid, "2026-12-14") != null)
        assertTrue(validateLunarRepeat(valid + mapOf("lunarMonth" to 13.0), "2026-12-13") != null)
        assertTrue(validateLunarRepeat(valid, "") != null)
        assertEquals(null, validateLunarRepeat(mapOf("type" to "yearly"), "2026-12-13"))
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
    fun legacySingleDigitReminderClocksDisplayInTheSharedClockForm() {
        val raw = JSONArray().put("9:5").put(JSONObject().put("time", "8:30")).toString()

        assertEquals(listOf("09:05", "08:30"), reminderTimeLabels(raw))
        assertEquals(listOf("09:05", "08:30"), reminderTimeLabels(appendReminderTime(raw, "08:30")))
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

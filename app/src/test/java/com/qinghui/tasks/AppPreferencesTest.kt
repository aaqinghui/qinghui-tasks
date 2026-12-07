package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Test

class AppPreferencesTest {
    @Test
    fun decodesConfiguredTabsInTheirSavedOrder() {
        assertEquals(
            listOf(MainTabId.Calendar, MainTabId.Tasks),
            decodeMainTabs("Calendar,Tasks"),
        )
    }

    @Test
    fun ignoresUnknownAndDuplicateTabs() {
        assertEquals(
            listOf(MainTabId.Matrix, MainTabId.Calendar),
            decodeMainTabs("Matrix, unknown, Calendar,Matrix"),
        )
    }

    @Test
    fun fallsBackToAllTabsWhenStoredValueIsMissingOrInvalid() {
        assertEquals(MainTabId.entries, decodeMainTabs(null))
        assertEquals(MainTabId.entries, decodeMainTabs("unknown"))
    }

    @Test
    fun normalizationKeepsOneReachablePage() {
        assertEquals(listOf(MainTabId.Tasks), normalizeMainTabs(emptyList()))
        assertEquals(
            listOf(MainTabId.Calendar, MainTabId.Matrix, MainTabId.Tasks),
            normalizeMainTabs(
                listOf(
                    MainTabId.Calendar,
                    MainTabId.Matrix,
                    MainTabId.Calendar,
                    MainTabId.Tasks,
                ),
            ),
        )
    }

    @Test
    fun upgradeAddsNewTabsToAnEntireLegacyBarPreservingOrderAndExplicitHiddenTabs() {
        val complete = listOf(MainTabId.Calendar, MainTabId.Tasks, MainTabId.Matrix)
        assertEquals(complete + listOf(MainTabId.Profile, MainTabId.Assistant), upgradeLegacyMainTabs(complete))
        val withProfile = complete + MainTabId.Profile
        assertEquals(withProfile + MainTabId.Assistant, upgradeLegacyMainTabs(withProfile))
        assertEquals(complete.take(2), upgradeLegacyMainTabs(complete.take(2)))
        assertEquals(listOf(MainTabId.Matrix), upgradeLegacyMainTabs(listOf(MainTabId.Matrix)))
        assertEquals(MainTabId.entries, upgradeLegacyMainTabs(MainTabId.entries))
    }

    @Test
    fun onlyAnUnmodifiedLegacyCompactLayoutReturnsToCalm() {
        val bare = com.qinghui.tasks.appearance.AppearanceConfig("compact", ThemeMode.Dark, ThemePalette.Ocean)
        assertEquals(true, bare.isBareCompactLayout())
        assertEquals(false, bare.copy(preset = "calm").isBareCompactLayout())
        assertEquals(false, bare.editLayer("editor") { it.copy(layout = mapOf("actions" to "bottom")) }.isBareCompactLayout())
    }
}

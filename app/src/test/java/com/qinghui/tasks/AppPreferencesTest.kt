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
}

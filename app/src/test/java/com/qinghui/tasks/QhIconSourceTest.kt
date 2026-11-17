package com.qinghui.tasks

import com.qinghui.tasks.design.QhIcons
import org.junit.Assert.assertEquals
import org.junit.Test

class QhIconSourceTest {
    @Test
    fun highFrequencyIconsUseUnifiedSemanticNames() {
        assertEquals("menu", QhIcons.Filled.Menu.name)
        assertEquals("search", QhIcons.Filled.Search.name)
        assertEquals("more_vertical", QhIcons.Filled.MoreVert.name)
        assertEquals("arrow_back", QhIcons.AutoMirrored.Filled.ArrowBack.name)
        assertEquals("calendar", QhIcons.Filled.CalendarMonth.name)
        assertEquals("list", QhIcons.Outlined.Checklist.name)
        assertEquals("tag", QhIcons.Filled.Sell.name)
        assertEquals("matrix", QhIcons.Outlined.GridView.name)
        assertEquals("link", QhIcons.Filled.Link.name)
        assertEquals("sort", QhIcons.Filled.Sort.name)
    }

    @Test
    fun formerTemporaryIconsUseUnifiedSvgNames() {
        assertEquals("tune", QhIcons.Filled.Tune.name)
        assertEquals("time", QhIcons.Filled.AccessTime.name)
        assertEquals("settings_suggest", QhIcons.Filled.SettingsSuggest.name)
        assertEquals("task_alt", QhIcons.Filled.TaskAlt.name)
    }
}

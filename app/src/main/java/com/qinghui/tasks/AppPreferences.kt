package com.qinghui.tasks

import android.content.Context
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.map
import java.io.IOException

internal enum class ThemeMode(val title: String) {
    System("跟随系统"),
    Light("浅色"),
    Dark("深色"),
}

internal enum class ThemePalette(val title: String) {
    Qinghui("清辉蓝"),
    Ocean("海松青"),
    Amber("琥珀橙"),
    Rose("暮云红"),
}

internal enum class MainTabId(val title: String) {
    Tasks("任务"),
    Matrix("矩阵"),
    Calendar("日历"),
}

internal enum class CompletedTasksMode(val title: String, val description: String) {
    Show("展开", "已完成任务始终显示在列表中"),
    Collapse("折叠", "仅显示已完成数量，点击后展开"),
    Hide("隐藏", "从任务和日历列表中隐藏，数据仍然保留"),
}

internal data class AppSettings(
    val themeMode: ThemeMode = ThemeMode.System,
    val themePalette: ThemePalette = ThemePalette.Qinghui,
    val dynamicColor: Boolean = false,
    val mainTabs: List<MainTabId> = MainTabId.entries,
    val completedTasksMode: CompletedTasksMode = CompletedTasksMode.Collapse,
)

private val Context.appSettingsDataStore by preferencesDataStore(name = "app_settings")

internal class AppPreferences(context: Context) {
    private val store = context.applicationContext.appSettingsDataStore

    val settings: Flow<AppSettings> = store.data
        .catch { error ->
            if (error is IOException) emit(emptyPreferences()) else throw error
        }
        .map { preferences ->
            AppSettings(
                themeMode = ThemeMode.entries.firstOrNull {
                    it.name == preferences[Keys.THEME_MODE]
                } ?: ThemeMode.System,
                themePalette = ThemePalette.entries.firstOrNull {
                    it.name == preferences[Keys.THEME_PALETTE]
                } ?: ThemePalette.Qinghui,
                dynamicColor = preferences[Keys.DYNAMIC_COLOR] ?: false,
                mainTabs = decodeMainTabs(preferences[Keys.MAIN_TABS]),
                completedTasksMode = CompletedTasksMode.entries.firstOrNull {
                    it.name == preferences[Keys.COMPLETED_MODE]
                } ?: CompletedTasksMode.Collapse,
            )
        }

    suspend fun setThemeMode(mode: ThemeMode) {
        store.edit { it[Keys.THEME_MODE] = mode.name }
    }

    suspend fun setThemePalette(palette: ThemePalette) {
        store.edit { it[Keys.THEME_PALETTE] = palette.name }
    }

    suspend fun setDynamicColor(enabled: Boolean) {
        store.edit { it[Keys.DYNAMIC_COLOR] = enabled }
    }

    suspend fun setMainTabs(tabs: List<MainTabId>) {
        val normalized = tabs.distinct().ifEmpty { listOf(MainTabId.Tasks) }
        store.edit { it[Keys.MAIN_TABS] = normalized.joinToString(",") { tab -> tab.name } }
    }

    suspend fun setCompletedTasksMode(mode: CompletedTasksMode) {
        store.edit { it[Keys.COMPLETED_MODE] = mode.name }
    }

    private fun decodeMainTabs(raw: String?): List<MainTabId> {
        val tabs = raw.orEmpty()
            .split(',')
            .mapNotNull { value -> MainTabId.entries.firstOrNull { it.name == value.trim() } }
            .distinct()
        return tabs.ifEmpty { MainTabId.entries }
    }

    private object Keys {
        val THEME_MODE = stringPreferencesKey("theme_mode")
        val THEME_PALETTE = stringPreferencesKey("theme_palette")
        val DYNAMIC_COLOR = booleanPreferencesKey("dynamic_color")
        val MAIN_TABS = stringPreferencesKey("main_tabs")
        val COMPLETED_MODE = stringPreferencesKey("completed_tasks_mode")
    }
}

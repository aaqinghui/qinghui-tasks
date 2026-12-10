package com.qinghui.tasks

import android.content.Context
import com.qinghui.tasks.interaction.QhControlPolicy
import androidx.datastore.core.DataMigration
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.appearance.AppearanceCatalog
import com.qinghui.tasks.appearance.AppearanceCodec
import com.qinghui.tasks.appearance.AppearanceConfig
import com.qinghui.tasks.appearance.AppearanceFormatException
import com.qinghui.tasks.data.normalizeTrashRetentionDays
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import java.io.IOException

/*
 * Root app preferences: theme/palette/text size/dynamic color, main-tab order, completed-task
 * mode, trash retention, calendar display flags and the applied appearance config.
 *
 * This DataStore and the migrations below are the only writer of these settings. Appearance is
 * dual-written to legacy keys so older readers keep working; new preferences must add a migration
 * for installed users instead of changing an existing key's meaning.
 */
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

internal enum class AppTextSize(val title: String) {
    Compact("紧凑"),
    Standard("标准"),
    Large("大号");

    val scale: Float get() = QhControlPolicy.fontScaleMultipliers[ordinal]
}

internal enum class MainTabId(val title: String) {
    Tasks("任务"),
    Matrix("矩阵"),
    Calendar("日历"),
    Profile("我的"),
    Assistant("助手"),
}

internal enum class CompletedTasksMode(val title: String, val description: String) {
    Show(
        QhInteractionRules.settingsCompletedModeTitle("show"),
        QhInteractionRules.settingsCompletedModeDescription("show"),
    ),
    Collapse(
        QhInteractionRules.settingsCompletedModeTitle("collapse"),
        QhInteractionRules.settingsCompletedModeDescription("collapse"),
    ),
    Hide(
        QhInteractionRules.settingsCompletedModeTitle("hide"),
        QhInteractionRules.settingsCompletedModeDescription("hide"),
    ),
}

internal data class AppSettings(
    val themeMode: ThemeMode = ThemeMode.System,
    val themePalette: ThemePalette = ThemePalette.Qinghui,
    val textSize: AppTextSize = AppTextSize.Standard,
    val dynamicColor: Boolean = false,
    val mainTabs: List<MainTabId> = MainTabId.entries,
    val completedTasksMode: CompletedTasksMode = CompletedTasksMode.Collapse,
    val trashRetentionDays: Int = QhInteractionRules.trashRetentionDefaultDays,
    val calendarMaxTasksPerDay: Int = QhInteractionRules.calendarTaskLimitDefault,
    val calendarTitleChars: Int = QhInteractionRules.calendarTitleCharsLong,
    val calendarShowLunar: Boolean = false,
    val calendarShowHolidays: Boolean = false,
    val calendarShowObservances: Boolean = false,
    val appearance: AppearanceConfig = AppearanceConfig(),
) {
    val calendarDisplay: CalendarDisplaySettings
        get() = CalendarDisplaySettings(
            maxTasksPerDay = normalizeCalendarTaskLimit(calendarMaxTasksPerDay),
            maxTitleChars = normalizeCalendarTitleChars(calendarTitleChars),
            showLunar = calendarShowLunar,
            showHolidays = calendarShowHolidays,
            showObservances = calendarShowHolidays && calendarShowObservances,
        )
}

internal fun normalizeMainTabs(tabs: List<MainTabId>): List<MainTabId> =
    tabs.distinct().ifEmpty { listOf(MainTabId.Tasks) }

internal fun decodeMainTabs(raw: String?): List<MainTabId> {
    val tabs = raw.orEmpty()
        .split(',')
        .mapNotNull { value -> MainTabId.entries.firstOrNull { it.name == value.trim() } }
        .distinct()
    // Unknown ids are dropped; an empty saved value falls back to all tabs for forward compatibility.
    return tabs.ifEmpty { MainTabId.entries }
}

internal fun upgradeLegacyMainTabs(tabs: List<MainTabId>): List<MainTabId> {
    val original = setOf(MainTabId.Tasks, MainTabId.Matrix, MainTabId.Calendar)
    val withProfile = original + MainTabId.Profile
    return when (tabs.toSet()) {
        original -> tabs + MainTabId.Profile + MainTabId.Assistant
        withProfile -> tabs + MainTabId.Assistant
        else -> tabs
    }
}

private class ProfileSettingsMigration(private val context: Context) : DataMigration<Preferences> {
    private val migrated = booleanPreferencesKey("profile_home_migrated")

    override suspend fun shouldMigrate(currentData: Preferences) = currentData[migrated] != true

    override suspend fun migrate(currentData: Preferences): Preferences {
        // The boolean key makes each migration idempotent across restarts and upgrades.
        val next = currentData.toMutablePreferences()
        currentData[Keys.MAIN_TABS]?.let { raw ->
            next[Keys.MAIN_TABS] = upgradeLegacyMainTabs(decodeMainTabs(raw)).joinToString(",") { it.name }
        }
        currentData[Keys.APPLIED_APPEARANCE]?.let { raw ->
            val codec = AppearanceCodec(AppearanceCatalog.get(context))
            try {
                val old = codec.read(raw)
                if (old.isBareCompactLayout()) {
                    next[Keys.APPLIED_APPEARANCE] = codec.write(old.copy(preset = "calm"))
                }
            } catch (_: AppearanceFormatException) {
                // Preserve the original text. The usual reader supplies its fallback.
            }
        }
        next[migrated] = true
        return next
    }

    override suspend fun cleanUp() = Unit
}

private class AssistantTabMigration : DataMigration<Preferences> {
    private val migrated = booleanPreferencesKey("assistant_tab_migrated")

    override suspend fun shouldMigrate(currentData: Preferences) = currentData[migrated] != true

    override suspend fun migrate(currentData: Preferences): Preferences {
        val next = currentData.toMutablePreferences()
        val raw = currentData[Keys.MAIN_TABS]
        if (raw != null) {
            val tabs = decodeMainTabs(raw)
            val oldDefault = setOf(MainTabId.Tasks, MainTabId.Matrix, MainTabId.Calendar, MainTabId.Profile)
            // Add the assistant tab only for the exact old default set, preserving custom layouts.
            if (tabs.toSet() == oldDefault) {
                next[Keys.MAIN_TABS] = (tabs + MainTabId.Assistant).joinToString(",") { it.name }
            }
        }
        next[migrated] = true
        return next
    }

    override suspend fun cleanUp() = Unit
}

private val Context.appSettingsDataStore by preferencesDataStore(
    name = "app_settings",
    produceMigrations = { listOf(ProfileSettingsMigration(it), AssistantTabMigration()) },
)

internal data class DisplayChange(
    val mode: ThemeMode? = null,
    val brand: ThemePalette? = null,
    val textSize: AppTextSize? = null,
    val dynamicColor: Boolean? = null,
)

internal class AppPreferences(context: Context) {
    private val appContext = context.applicationContext
    private val store = appContext.appSettingsDataStore
    private val catalog by lazy { AppearanceCatalog.get(appContext) }
    private val appearanceCodec by lazy { AppearanceCodec(catalog) }
    private val defaultAppearance by lazy { AppearanceConfig(preset = catalog.defaultPreset) }

    val settings: Flow<AppSettings> = flow {
        var lastAppearance: String? = null
        var appearance = defaultAppearance
        store.data.catch { error ->
            if (error is IOException) emit(emptyPreferences()) else throw error
        }.collect { preferences ->
            val raw = preferences[Keys.APPLIED_APPEARANCE]
            // Decode only when the stored text changes; parsing it on every emission would be wasted work.
            if (raw != lastAppearance) {
                appearance = try {
                    raw?.let(appearanceCodec::read) ?: defaultAppearance
                } catch (_: AppearanceFormatException) {
                    defaultAppearance
                }
                lastAppearance = raw
            }
            emit(AppSettings(
                appearance = appearance,
                themeMode = appearance.mode ?: ThemeMode.entries.firstOrNull {
                    it.name == preferences[Keys.THEME_MODE]
                } ?: ThemeMode.System,
                themePalette = appearance.brand ?: ThemePalette.entries.firstOrNull {
                    it.name == preferences[Keys.THEME_PALETTE]
                } ?: ThemePalette.Qinghui,
                textSize = AppTextSize.entries.firstOrNull {
                    it.name == preferences[Keys.TEXT_SIZE]
                } ?: AppTextSize.Standard,
                dynamicColor = preferences[Keys.DYNAMIC_COLOR] ?: false,
                mainTabs = decodeMainTabs(preferences[Keys.MAIN_TABS]),
                completedTasksMode = CompletedTasksMode.entries.firstOrNull {
                    it.name == preferences[Keys.COMPLETED_MODE]
                } ?: CompletedTasksMode.Collapse,
                trashRetentionDays = normalizeTrashRetentionDays(
                    preferences[Keys.TRASH_RETENTION_DAYS] ?: QhInteractionRules.trashRetentionDefaultDays,
                ),
                calendarMaxTasksPerDay = normalizeCalendarTaskLimit(
                    preferences[Keys.CALENDAR_MAX_TASKS_PER_DAY]
                        ?: QhInteractionRules.calendarTaskLimitDefault,
                ),
                calendarTitleChars = normalizeCalendarTitleChars(
                    preferences[Keys.CALENDAR_TITLE_CHARS]
                        ?: QhInteractionRules.calendarTitleCharsLong,
                ),
                calendarShowLunar = preferences[Keys.CALENDAR_SHOW_LUNAR] ?: false,
                calendarShowHolidays = preferences[Keys.CALENDAR_SHOW_HOLIDAYS] ?: false,
                calendarShowObservances = preferences[Keys.CALENDAR_SHOW_OBSERVANCES] ?: false,
            ))
        }
    }.flowOn(Dispatchers.IO)

    suspend fun updateDisplay(change: DisplayChange) {
        store.edit { prefs ->
            if (change.mode != null || change.brand != null) {
                val existing = prefs[Keys.APPLIED_APPEARANCE]?.let { raw ->
                    try { appearanceCodec.read(raw) } catch (_: AppearanceFormatException) { null }
                } ?: defaultAppearance
                val next = existing.copy(mode = change.mode ?: existing.mode, brand = change.brand ?: existing.brand)
                prefs[Keys.APPLIED_APPEARANCE] = appearanceCodec.write(next)
            }
            change.mode?.let { prefs[Keys.THEME_MODE] = it.name }
            change.brand?.let { prefs[Keys.THEME_PALETTE] = it.name }
            change.textSize?.let { prefs[Keys.TEXT_SIZE] = it.name }
            change.dynamicColor?.let { prefs[Keys.DYNAMIC_COLOR] = it }
        }
        // Widgets read colors outside Compose, so they must be refreshed after a display change.
        refreshAppearanceWidgets(appContext)
    }

    suspend fun applyAppearance(config: AppearanceConfig, textSize: AppTextSize, dynamicColor: Boolean) {
        store.edit { preferences ->
            preferences[Keys.APPLIED_APPEARANCE] = appearanceCodec.write(config)
            config.mode?.let { preferences[Keys.THEME_MODE] = it.name }
            config.brand?.let { preferences[Keys.THEME_PALETTE] = it.name }
            preferences[Keys.TEXT_SIZE] = textSize.name
            preferences[Keys.DYNAMIC_COLOR] = dynamicColor
        }
        refreshAppearanceWidgets(appContext)
    }

    suspend fun setMainTabs(tabs: List<MainTabId>) {
        val normalized = normalizeMainTabs(tabs)
        store.edit { it[Keys.MAIN_TABS] = normalized.joinToString(",") { tab -> tab.name } }
    }

    suspend fun setCompletedTasksMode(mode: CompletedTasksMode) {
        store.edit { it[Keys.COMPLETED_MODE] = mode.name }
    }

    suspend fun setTrashRetentionDays(days: Int) {
        store.edit { it[Keys.TRASH_RETENTION_DAYS] = normalizeTrashRetentionDays(days) }
    }

    suspend fun setCalendarMaxTasksPerDay(value: Int) {
        store.edit { it[Keys.CALENDAR_MAX_TASKS_PER_DAY] = normalizeCalendarTaskLimit(value) }
    }

    suspend fun setCalendarTitleChars(value: Int) {
        store.edit { it[Keys.CALENDAR_TITLE_CHARS] = normalizeCalendarTitleChars(value) }
    }

    suspend fun setCalendarShowLunar(value: Boolean) {
        store.edit { it[Keys.CALENDAR_SHOW_LUNAR] = value }
    }

    suspend fun setCalendarShowHolidays(value: Boolean) {
        store.edit { it[Keys.CALENDAR_SHOW_HOLIDAYS] = value }
    }

    suspend fun setCalendarShowObservances(value: Boolean) {
        store.edit { it[Keys.CALENDAR_SHOW_OBSERVANCES] = value }
    }

    /** Drop a stale observance flag left by builds that allowed it without holidays. */
    suspend fun normalizeCalendarDisplayFlags() {
        store.edit { preferences ->
            if (preferences[Keys.CALENDAR_SHOW_HOLIDAYS] != true) {
                preferences[Keys.CALENDAR_SHOW_OBSERVANCES] = false
            }
        }
    }

}

private object Keys {
    val APPLIED_APPEARANCE = stringPreferencesKey("applied_appearance_v2")
    val THEME_MODE = stringPreferencesKey("theme_mode")
    val THEME_PALETTE = stringPreferencesKey("theme_palette")
    val TEXT_SIZE = stringPreferencesKey("text_size")
    val DYNAMIC_COLOR = booleanPreferencesKey("dynamic_color")
    val MAIN_TABS = stringPreferencesKey("main_tabs")
    val COMPLETED_MODE = stringPreferencesKey("completed_tasks_mode")
    val TRASH_RETENTION_DAYS = intPreferencesKey("trash_retention_days")
    val CALENDAR_MAX_TASKS_PER_DAY = intPreferencesKey("calendar_max_tasks_per_day")
    val CALENDAR_TITLE_CHARS = intPreferencesKey("calendar_title_chars")
    val CALENDAR_SHOW_LUNAR = booleanPreferencesKey("calendar_show_lunar")
    val CALENDAR_SHOW_HOLIDAYS = booleanPreferencesKey("calendar_show_holidays")
    val CALENDAR_SHOW_OBSERVANCES = booleanPreferencesKey("calendar_show_observances")
}

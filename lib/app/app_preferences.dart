import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../application/navigation_controller.dart';
import '../design/qh_theme.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw StateError('sharedPreferencesProvider must be overridden at startup');
});

enum QhTextSize {
  compact('紧凑', 0.92),
  standard('标准', 1),
  large('大号', 1.12);

  const QhTextSize(this.label, this.scale);

  final String label;
  final double scale;
}

abstract final class QhPreferenceOptions {
  static const trashRetentionDays = [7, 30, 90, 0];
  static const trashRetentionDefault = 30;
  static const calendarTaskLimits = [3, 4, 5, 6];
  static const calendarTaskLimitDefault = 5;
  static const calendarTitleChars = [4, 6, 8];
  static const calendarTitleCharsDefault = 8;

  static String trashRetentionLabel(int days) {
    return switch (days) {
      7 => '7 天',
      30 => '30 天',
      90 => '90 天',
      0 => '永久',
      _ => '30 天',
    };
  }

  static int normalizeTrashRetention(int? days) {
    return trashRetentionDays.contains(days) ? days! : trashRetentionDefault;
  }

  static int normalizeCalendarTaskLimit(int? value) {
    return calendarTaskLimits.contains(value)
        ? value!
        : calendarTaskLimitDefault;
  }

  static int normalizeCalendarTitleChars(int? value) {
    return calendarTitleChars.contains(value)
        ? value!
        : calendarTitleCharsDefault;
  }
}

class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.system,
    this.palette = QhPaletteName.qinghui,
    this.textSize = QhTextSize.standard,
    this.dynamicColor = false,
    this.mainTabs = const [
      MainTab.tasks,
      MainTab.matrix,
      MainTab.calendar,
      MainTab.mine,
      MainTab.assistant,
    ],
    this.completedMode = CompletedDisplayMode.collapse,
    this.trashRetentionDays = QhPreferenceOptions.trashRetentionDefault,
    this.calendarMaxTasksPerDay = QhPreferenceOptions.calendarTaskLimitDefault,
    this.calendarTitleChars = QhPreferenceOptions.calendarTitleCharsDefault,
    this.showLunar = false,
    this.showHolidays = false,
    this.showObservances = false,
    this.calendarCategoryIds = const [],
    this.calendarProjectId = '全部',
    this.calendarTagId = '全部',
    this.calendarPriority = '全部',
  });

  final ThemeMode themeMode;
  final QhPaletteName palette;
  final QhTextSize textSize;
  final bool dynamicColor;
  final List<MainTab> mainTabs;
  final CompletedDisplayMode completedMode;
  final int trashRetentionDays;
  final int calendarMaxTasksPerDay;
  final int calendarTitleChars;
  final bool showLunar;
  final bool showHolidays;
  final bool showObservances;
  final List<String> calendarCategoryIds;
  final String calendarProjectId;
  final String calendarTagId;
  final String calendarPriority;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    QhPaletteName? palette,
    QhTextSize? textSize,
    bool? dynamicColor,
    List<MainTab>? mainTabs,
    CompletedDisplayMode? completedMode,
    int? trashRetentionDays,
    int? calendarMaxTasksPerDay,
    int? calendarTitleChars,
    bool? showLunar,
    bool? showHolidays,
    bool? showObservances,
    List<String>? calendarCategoryIds,
    String? calendarProjectId,
    String? calendarTagId,
    String? calendarPriority,
  }) {
    return AppPreferences(
      themeMode: themeMode ?? this.themeMode,
      palette: palette ?? this.palette,
      textSize: textSize ?? this.textSize,
      dynamicColor: dynamicColor ?? this.dynamicColor,
      mainTabs: mainTabs ?? this.mainTabs,
      completedMode: completedMode ?? this.completedMode,
      trashRetentionDays: trashRetentionDays ?? this.trashRetentionDays,
      calendarMaxTasksPerDay:
          calendarMaxTasksPerDay ?? this.calendarMaxTasksPerDay,
      calendarTitleChars: calendarTitleChars ?? this.calendarTitleChars,
      showLunar: showLunar ?? this.showLunar,
      showHolidays: showHolidays ?? this.showHolidays,
      showObservances: showObservances ?? this.showObservances,
      calendarCategoryIds: calendarCategoryIds ?? this.calendarCategoryIds,
      calendarProjectId: calendarProjectId ?? this.calendarProjectId,
      calendarTagId: calendarTagId ?? this.calendarTagId,
      calendarPriority: calendarPriority ?? this.calendarPriority,
    );
  }
}

enum CompletedDisplayMode {
  show('展开', '已完成任务始终显示在列表中'),
  collapse('折叠', '仅显示已完成数量，点击后展开'),
  hide('隐藏', '从任务和日历列表中隐藏，数据仍然保留');

  const CompletedDisplayMode(this.label, this.description);

  final String label;
  final String description;
}

class AppPreferencesController extends Notifier<AppPreferences> {
  late SharedPreferences _preferences;

  @override
  AppPreferences build() {
    _preferences = ref.watch(sharedPreferencesProvider);
    return AppPreferences(
      themeMode: _themeMode(_preferences.getString(_themeModeKey)),
      palette: _palette(_preferences.getString(_paletteKey)),
      textSize: _textSize(_preferences.getString(_textSizeKey)),
      dynamicColor: _preferences.getBool(_dynamicColorKey) ?? false,
      mainTabs: _mainTabs(_preferences.getStringList(_mainTabsKey)),
      completedMode: _completedMode(_preferences.getString(_completedModeKey)),
      trashRetentionDays: QhPreferenceOptions.normalizeTrashRetention(
        _preferences.getInt(_trashRetentionDaysKey),
      ),
      calendarMaxTasksPerDay: QhPreferenceOptions.normalizeCalendarTaskLimit(
        _preferences.getInt(_calendarMaxTasksPerDayKey),
      ),
      calendarTitleChars: QhPreferenceOptions.normalizeCalendarTitleChars(
        _preferences.getInt(_calendarTitleCharsKey),
      ),
      showLunar: _preferences.getBool(_showLunarKey) ?? false,
      showHolidays: _preferences.getBool(_showHolidaysKey) ?? false,
      showObservances: _preferences.getBool(_showObservancesKey) ?? false,
      calendarCategoryIds:
          _preferences.getStringList(_calendarCategoryIdsKey) ?? const [],
      calendarProjectId: _preferences.getString(_calendarProjectIdKey) ?? '全部',
      calendarTagId: _preferences.getString(_calendarTagIdKey) ?? '全部',
      calendarPriority: _preferences.getString(_calendarPriorityKey) ?? '全部',
    );
  }

  void setThemeMode(ThemeMode value) {
    state = state.copyWith(themeMode: value);
    _preferences.setString(_themeModeKey, value.name);
  }

  void setPalette(QhPaletteName value) {
    state = state.copyWith(palette: value, dynamicColor: false);
    _preferences.setString(_paletteKey, value.name);
    _preferences.setBool(_dynamicColorKey, false);
  }

  void setTextSize(QhTextSize value) {
    state = state.copyWith(textSize: value);
    _preferences.setString(_textSizeKey, value.name);
  }

  void setDynamicColor(bool value) {
    state = state.copyWith(dynamicColor: value);
    _preferences.setBool(_dynamicColorKey, value);
  }

  void setMainTabs(List<MainTab> tabs) {
    final normalized = tabs.toSet().toList(growable: false);
    final safe = normalized.isEmpty ? const [MainTab.tasks] : normalized;
    state = state.copyWith(mainTabs: safe);
    _preferences.setStringList(
      _mainTabsKey,
      safe.map((tab) => tab.name).toList(growable: false),
    );
  }

  void setCompletedMode(CompletedDisplayMode value) {
    state = state.copyWith(completedMode: value);
    _preferences.setString(_completedModeKey, value.name);
  }

  void setTrashRetentionDays(int value) {
    final normalized = QhPreferenceOptions.normalizeTrashRetention(value);
    state = state.copyWith(trashRetentionDays: normalized);
    _preferences.setInt(_trashRetentionDaysKey, normalized);
  }

  void setCalendarMaxTasksPerDay(int value) {
    final normalized = QhPreferenceOptions.normalizeCalendarTaskLimit(value);
    state = state.copyWith(calendarMaxTasksPerDay: normalized);
    _preferences.setInt(_calendarMaxTasksPerDayKey, normalized);
  }

  void setCalendarTitleChars(int value) {
    final normalized = QhPreferenceOptions.normalizeCalendarTitleChars(value);
    state = state.copyWith(calendarTitleChars: normalized);
    _preferences.setInt(_calendarTitleCharsKey, normalized);
  }

  void setShowLunar(bool value) {
    state = state.copyWith(showLunar: value);
    _preferences.setBool(_showLunarKey, value);
  }

  void setShowHolidays(bool value) {
    state = state.copyWith(
      showHolidays: value,
      showObservances: value ? state.showObservances : false,
    );
    _preferences.setBool(_showHolidaysKey, value);
    if (!value) _preferences.setBool(_showObservancesKey, false);
  }

  void setShowObservances(bool value) {
    if (value && !state.showHolidays) return;
    state = state.copyWith(showObservances: value);
    _preferences.setBool(_showObservancesKey, value);
  }

  void setCalendarFilter({
    Set<String>? categoryIds,
    String? projectId,
    String? tagId,
    String? priority,
  }) {
    final nextCategories = categoryIds == null
        ? state.calendarCategoryIds
        : (categoryIds.toList(growable: false)..sort());
    final nextProject = projectId ?? state.calendarProjectId;
    final nextTag = tagId ?? state.calendarTagId;
    final nextPriority = priority ?? state.calendarPriority;
    state = state.copyWith(
      calendarCategoryIds: nextCategories,
      calendarProjectId: nextProject,
      calendarTagId: nextTag,
      calendarPriority: nextPriority,
    );
    if (nextCategories.isEmpty) {
      _preferences.remove(_calendarCategoryIdsKey);
    } else {
      _preferences.setStringList(_calendarCategoryIdsKey, nextCategories);
    }
    if (nextProject == '全部') {
      _preferences.remove(_calendarProjectIdKey);
    } else {
      _preferences.setString(_calendarProjectIdKey, nextProject);
    }
    if (nextTag == '全部') {
      _preferences.remove(_calendarTagIdKey);
    } else {
      _preferences.setString(_calendarTagIdKey, nextTag);
    }
    if (nextPriority == '全部') {
      _preferences.remove(_calendarPriorityKey);
    } else {
      _preferences.setString(_calendarPriorityKey, nextPriority);
    }
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesController, AppPreferences>(
      AppPreferencesController.new,
    );

const _themeModeKey = 'appearance.theme_mode';
const _paletteKey = 'appearance.palette';
const _textSizeKey = 'appearance.text_size';
const _dynamicColorKey = 'appearance.dynamic_color';
const _mainTabsKey = 'shell.main_tabs';
const _completedModeKey = 'tasks.completed_mode';
const _trashRetentionDaysKey = 'tasks.trash_retention_days';
const _calendarMaxTasksPerDayKey = 'calendar.max_tasks_per_day';
const _calendarTitleCharsKey = 'calendar.title_chars';
const _showLunarKey = 'calendar.show_lunar';
const _showHolidaysKey = 'calendar.show_holidays';
const _showObservancesKey = 'calendar.show_observances';
const _calendarCategoryIdsKey = 'calendar.filter_categories';
const _calendarProjectIdKey = 'calendar.filter_project';
const _calendarTagIdKey = 'calendar.filter_tag';
const _calendarPriorityKey = 'calendar.filter_priority';

ThemeMode _themeMode(String? value) {
  return switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

QhPaletteName _palette(String? value) {
  return QhPaletteName.values.firstWhere(
    (item) => item.name == value,
    orElse: () => QhPaletteName.qinghui,
  );
}

QhTextSize _textSize(String? value) {
  return QhTextSize.values.firstWhere(
    (item) => item.name == value,
    orElse: () => QhTextSize.standard,
  );
}

List<MainTab> _mainTabs(List<String>? values) {
  if (values == null || values.isEmpty) return MainTab.values;
  final decoded = <MainTab>[];
  for (final value in values) {
    for (final tab in MainTab.values) {
      if (tab.name == value && !decoded.contains(tab)) decoded.add(tab);
    }
  }
  return decoded.isEmpty ? MainTab.values : decoded;
}

CompletedDisplayMode _completedMode(String? value) {
  return CompletedDisplayMode.values.firstWhere(
    (item) => item.name == value,
    orElse: () => CompletedDisplayMode.collapse,
  );
}

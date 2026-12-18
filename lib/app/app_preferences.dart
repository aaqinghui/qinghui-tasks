import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design/qh_theme.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw StateError('sharedPreferencesProvider must be overridden at startup');
});

enum QhTextSize {
  compact('紧凑', 0.92),
  standard('标准', 1),
  large('较大', 1.12);

  const QhTextSize(this.label, this.scale);

  final String label;
  final double scale;
}

class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.system,
    this.palette = QhPaletteName.qinghui,
    this.textSize = QhTextSize.standard,
    this.completedMode = CompletedDisplayMode.collapse,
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
  final CompletedDisplayMode completedMode;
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
    CompletedDisplayMode? completedMode,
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
      completedMode: completedMode ?? this.completedMode,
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
  show('展开显示'),
  collapse('折叠'),
  hide('隐藏');

  const CompletedDisplayMode(this.label);

  final String label;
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
      completedMode: _completedMode(_preferences.getString(_completedModeKey)),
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
    state = state.copyWith(palette: value);
    _preferences.setString(_paletteKey, value.name);
  }

  void setTextSize(QhTextSize value) {
    state = state.copyWith(textSize: value);
    _preferences.setString(_textSizeKey, value.name);
  }

  void setCompletedMode(CompletedDisplayMode value) {
    state = state.copyWith(completedMode: value);
    _preferences.setString(_completedModeKey, value.name);
  }

  void setShowLunar(bool value) {
    state = state.copyWith(showLunar: value);
    _preferences.setBool(_showLunarKey, value);
  }

  void setShowHolidays(bool value) {
    state = state.copyWith(showHolidays: value);
    _preferences.setBool(_showHolidaysKey, value);
  }

  void setShowObservances(bool value) {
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
const _completedModeKey = 'tasks.completed_mode';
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

CompletedDisplayMode _completedMode(String? value) {
  return CompletedDisplayMode.values.firstWhere(
    (item) => item.name == value,
    orElse: () => CompletedDisplayMode.collapse,
  );
}

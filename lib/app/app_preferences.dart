// Single persisted-preferences boundary for display, navigation and layout.
// Appearance V2 rules are validated before storage and legacy display keys
// stay synchronized; task data never depends on these UI preferences.
import 'dart:async';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../application/navigation_controller.dart';
import '../data/repositories/navigation_repository.dart';
import '../design/qh_appearance.dart';
import '../design/qh_theme.dart';
import '../domain/models/appearance.dart';
import '../domain/services/appearance_codec.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw StateError('sharedPreferencesProvider must be overridden at startup');
});

final navigationRepositoryProvider = Provider<NavigationRepository?>(
  (ref) => null,
);
NavigationLayout _storedNavigation(
  SharedPreferences prefs, {
  bool fresh = false,
}) {
  T? read<T>(T? Function(String) lookup, String key) {
    try {
      return lookup(key);
    } on TypeError {
      return null;
    }
  }

  final ids = read(prefs.getStringList, NavigationLayout.tabsKey);
  final mode = read(prefs.getString, NavigationLayout.modeKey);
  return NavigationLayout(
    _mainTabs(ids),
    BottomMode.values.where((m) => m.name == mode).firstOrNull ??
        (fresh ? BottomMode.more : BottomMode.scroll),
  );
}

void initializeNavigation(
  NavigationRepository repo,
  SharedPreferences prefs, {
  required bool fresh,
}) {
  repo.initialize(_storedNavigation(prefs, fresh: fresh));
}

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
    this.bottomMode = BottomMode.scroll,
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
    this.hiddenFilterKeys = const {},
    this.appearance = const AppearanceConfig(),
  });

  final ThemeMode themeMode;
  final QhPaletteName palette;
  final QhTextSize textSize;
  final bool dynamicColor;
  final List<MainTab> mainTabs;
  final BottomMode bottomMode;
  NavigationLayout get navigation => NavigationLayout(mainTabs, bottomMode);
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
  final Set<String> hiddenFilterKeys;
  final AppearanceConfig appearance;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    QhPaletteName? palette,
    QhTextSize? textSize,
    bool? dynamicColor,
    List<MainTab>? mainTabs,
    BottomMode? bottomMode,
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
    Set<String>? hiddenFilterKeys,
    AppearanceConfig? appearance,
  }) {
    return AppPreferences(
      themeMode: themeMode ?? this.themeMode,
      palette: palette ?? this.palette,
      textSize: textSize ?? this.textSize,
      dynamicColor: dynamicColor ?? this.dynamicColor,
      mainTabs: mainTabs ?? this.mainTabs,
      bottomMode: bottomMode ?? this.bottomMode,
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
      hiddenFilterKeys: hiddenFilterKeys ?? this.hiddenFilterKeys,
      appearance: appearance ?? this.appearance,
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
  late final AppearanceCodec _appearanceCodec = AppearanceCodec(
    qhAppearanceCatalog,
  );

  @override
  AppPreferences build() {
    _preferences = ref.watch(sharedPreferencesProvider);
    final appearance = _decodeAppearance(
      _preferences.getString(_appearanceRulesKey),
    );
    final navigation =
        ref.watch(navigationRepositoryProvider)?.current ??
        _storedNavigation(_preferences);
    final storedMode = _themeMode(_preferences.getString(_themeModeKey));
    final storedPalette = _palette(_preferences.getString(_paletteKey));
    return AppPreferences(
      themeMode: appearance.mode == null
          ? storedMode
          : _themeModeFromAppearance(appearance.mode!),
      palette: appearance.brand == null
          ? storedPalette
          : _paletteFromAppearance(appearance.brand!),
      textSize: _textSize(_preferences.getString(_textSizeKey)),
      dynamicColor: _preferences.getBool(_dynamicColorKey) ?? false,
      mainTabs: navigation.tabs,
      bottomMode: navigation.mode,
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
      hiddenFilterKeys:
          _preferences.getStringList(_hiddenFilterKeysKey)?.toSet() ?? const {},
      appearance: appearance,
    );
  }

  void setThemeMode(ThemeMode value) {
    final appearance = state.appearance.copyWith(
      mode: _appearanceFromThemeMode(value),
    );
    state = state.copyWith(themeMode: value, appearance: appearance);
    _preferences.setString(_themeModeKey, value.name);
    _preferences.setString(
      _appearanceRulesKey,
      _appearanceCodec.write(appearance),
    );
  }

  void setPalette(QhPaletteName value) {
    final appearance = state.appearance.copyWith(
      brand: _appearanceFromPalette(value),
    );
    state = state.copyWith(
      palette: value,
      dynamicColor: false,
      appearance: appearance,
    );
    _preferences.setString(_paletteKey, value.name);
    _preferences.setString(
      _appearanceRulesKey,
      _appearanceCodec.write(appearance),
    );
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
    saveNavigation(NavigationLayout(safe, state.bottomMode));
  }

  void saveNavigation(NavigationLayout next, {NavigationLayout? expected}) {
    ref
        .read(navigationRepositoryProvider)
        ?.save(next, expected: expected ?? state.navigation);
    _publishNavigation(next);
  }

  void refreshNavigation() {
    final next = ref.read(navigationRepositoryProvider)?.reconcile();
    if (next != null) _publishNavigation(next);
  }

  void _publishNavigation(NavigationLayout next) {
    if (state.bottomMode == next.mode &&
        listEquals(state.mainTabs, next.tabs)) {
      return;
    }
    state = state.copyWith(mainTabs: next.tabs, bottomMode: next.mode);
    unawaited(_mirrorNavigation(next));
  }

  Future<void> _mirrorNavigation(NavigationLayout layout) async {
    try {
      await Future.wait([
        _preferences.setStringList(
          NavigationLayout.tabsKey,
          layout.tabs.map((t) => t.name).toList(),
        ),
        _preferences.setString(NavigationLayout.modeKey, layout.mode.name),
      ]);
    } on Object {
      // The committed SQLite record remains authoritative after cache failure.
    }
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

  Future<void> _filterWrites = Future<void>.value();

  /// Visibility is stored as one list. Derive each edit after the preceding
  /// write settles so a failed change cannot leak into another filter.
  Future<bool> setFilterVisible(String key, bool visible) {
    final store = _preferences;
    final write = _filterWrites.then((_) async {
      if (key.isEmpty || !ref.mounted || !identical(store, _preferences)) {
        return false;
      }
      final previous = state.hiddenFilterKeys;
      final alreadyVisible = !previous.contains(key);
      if (alreadyVisible == visible) return true;
      final next = {...previous};
      if (visible) {
        next.remove(key);
      } else {
        next.add(key);
      }
      Future<bool> persist(Set<String> hidden) async {
        try {
          return hidden.isEmpty
              ? await store.remove(_hiddenFilterKeysKey)
              : await store.setStringList(
                  _hiddenFilterKeysKey,
                  hidden.toList()..sort(),
                );
        } catch (_) {
          return false;
        }
      }

      if (!await persist(next)) {
        // SharedPreferences also mutates its in-process cache on rejection.
        await persist(previous);
        return false;
      }
      if (!ref.mounted || !identical(store, _preferences)) return false;
      state = state.copyWith(hiddenFilterKeys: next);
      return true;
    });
    _filterWrites = write.then<void>((_) {});
    return write;
  }

  /// Applies one complete appearance draft and rolls back on storage failure.
  /// When the platform lacks dynamic color, applying a draft clears the flag.
  Future<void> applyAppearance(
    AppearanceConfig config, {
    bool? dynamicColorSupported,
  }) async {
    final encoded = _appearanceCodec.write(config);
    final nextMode = config.mode == null
        ? state.themeMode
        : _themeModeFromAppearance(config.mode!);
    final nextPalette = config.brand == null
        ? state.palette
        : _paletteFromAppearance(config.brand!);
    final clampDynamic = config.brand != null || dynamicColorSupported == false;
    final nextDynamicColor = clampDynamic ? false : state.dynamicColor;
    final previousRules = _preferences.getString(_appearanceRulesKey);
    final previousMode = _preferences.getString(_themeModeKey);
    final previousPalette = _preferences.getString(_paletteKey);
    final previousDynamic = _preferences.getBool(_dynamicColorKey);
    try {
      await _preferences.setString(_appearanceRulesKey, encoded);
      if (config.mode != null) {
        await _preferences.setString(_themeModeKey, nextMode.name);
      }
      if (config.brand != null) {
        await _preferences.setString(_paletteKey, nextPalette.name);
      }
      if (clampDynamic) {
        await _preferences.setBool(_dynamicColorKey, false);
      }
    } catch (_) {
      await _restoreString(_appearanceRulesKey, previousRules);
      await _restoreString(_themeModeKey, previousMode);
      await _restoreString(_paletteKey, previousPalette);
      await _restoreBool(_dynamicColorKey, previousDynamic);
      rethrow;
    }
    state = state.copyWith(
      appearance: config,
      themeMode: nextMode,
      palette: nextPalette,
      dynamicColor: nextDynamicColor,
    );
  }

  Future<void> _restoreString(String key, String? value) async {
    if (value == null) {
      await _preferences.remove(key);
    } else {
      await _preferences.setString(key, value);
    }
  }

  Future<void> _restoreBool(String key, bool? value) async {
    if (value == null) {
      await _preferences.remove(key);
    } else {
      await _preferences.setBool(key, value);
    }
  }

  AppearanceConfig _decodeAppearance(String? raw) {
    if (raw == null || raw.isEmpty) {
      return AppearanceConfig(preset: qhAppearanceCatalog.defaultPreset);
    }
    try {
      return _appearanceCodec.read(raw);
    } on AppearanceFormatException {
      return AppearanceConfig(preset: qhAppearanceCatalog.defaultPreset);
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
const _hiddenFilterKeysKey = 'filters.hidden_navigation';
const _appearanceRulesKey = 'appearance.rules_v2';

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

AppearanceMode _appearanceFromThemeMode(ThemeMode value) {
  return switch (value) {
    ThemeMode.light => AppearanceMode.light,
    ThemeMode.dark => AppearanceMode.dark,
    ThemeMode.system => AppearanceMode.system,
  };
}

ThemeMode _themeModeFromAppearance(AppearanceMode value) {
  return switch (value) {
    AppearanceMode.light => ThemeMode.light,
    AppearanceMode.dark => ThemeMode.dark,
    AppearanceMode.system => ThemeMode.system,
  };
}

AppearanceBrand _appearanceFromPalette(QhPaletteName value) {
  return AppearanceBrand.values.firstWhere((item) => item.name == value.name);
}

QhPaletteName _paletteFromAppearance(AppearanceBrand value) {
  return QhPaletteName.values.firstWhere((item) => item.name == value.name);
}

List<MainTab> _mainTabs(List<String>? values) {
  if (values == null || values.isEmpty) return MainTab.defaults;
  final decoded = <MainTab>[];
  for (final value in values) {
    for (final tab in MainTab.values) {
      if (tab.name == value && !decoded.contains(tab)) decoded.add(tab);
    }
  }
  return decoded.isEmpty ? MainTab.defaults : decoded;
}

CompletedDisplayMode _completedMode(String? value) {
  return CompletedDisplayMode.values.firstWhere(
    (item) => item.name == value,
    orElse: () => CompletedDisplayMode.collapse,
  );
}

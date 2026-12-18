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
  });

  final ThemeMode themeMode;
  final QhPaletteName palette;
  final QhTextSize textSize;
  final CompletedDisplayMode completedMode;
  final bool showLunar;
  final bool showHolidays;
  final bool showObservances;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    QhPaletteName? palette,
    QhTextSize? textSize,
    CompletedDisplayMode? completedMode,
    bool? showLunar,
    bool? showHolidays,
    bool? showObservances,
  }) {
    return AppPreferences(
      themeMode: themeMode ?? this.themeMode,
      palette: palette ?? this.palette,
      textSize: textSize ?? this.textSize,
      completedMode: completedMode ?? this.completedMode,
      showLunar: showLunar ?? this.showLunar,
      showHolidays: showHolidays ?? this.showHolidays,
      showObservances: showObservances ?? this.showObservances,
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

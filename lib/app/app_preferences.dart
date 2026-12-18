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
  });

  final ThemeMode themeMode;
  final QhPaletteName palette;
  final QhTextSize textSize;
  final CompletedDisplayMode completedMode;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    QhPaletteName? palette,
    QhTextSize? textSize,
    CompletedDisplayMode? completedMode,
  }) {
    return AppPreferences(
      themeMode: themeMode ?? this.themeMode,
      palette: palette ?? this.palette,
      textSize: textSize ?? this.textSize,
      completedMode: completedMode ?? this.completedMode,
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
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesController, AppPreferences>(
      AppPreferencesController.new,
    );

const _themeModeKey = 'appearance.theme_mode';
const _paletteKey = 'appearance.palette';
const _textSizeKey = 'appearance.text_size';
const _completedModeKey = 'tasks.completed_mode';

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

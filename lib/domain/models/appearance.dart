// Versioned appearance rules shared by settings, preview and the theme.
// Inheritance order is preset -> global -> global role -> page -> page role.
import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart';

const _unset = Object();
const _deep = DeepCollectionEquality();

/// Display mode carried by a portable appearance rule set.
enum AppearanceMode { system, light, dark }

/// Brand palette carried by a portable appearance rule set.
enum AppearanceBrand { qinghui, ocean, amber, rose }

/// Spacing rhythm resolved from tokens when no explicit rule applies.
enum AppearanceRhythm {
  compact('compact', '紧凑'),
  regular('regular', '标准'),
  roomy('roomy', '宽松');

  const AppearanceRhythm(this.id, this.label);

  final String id;
  final String label;
}

/// Optional style overrides for one layer or component role.
class AppearanceStyle {
  const AppearanceStyle({this.radius, this.rhythm, this.accent});

  final int? radius;
  final AppearanceRhythm? rhythm;
  final String? accent;

  bool get isEmpty => radius == null && rhythm == null && accent == null;

  AppearanceStyle overlay(AppearanceStyle? override) {
    if (override == null) return this;
    return AppearanceStyle(
      radius: override.radius ?? radius,
      rhythm: override.rhythm ?? rhythm,
      accent: override.accent ?? accent,
    );
  }

  AppearanceStyle copyWith({
    Object? radius = _unset,
    Object? rhythm = _unset,
    Object? accent = _unset,
  }) {
    return AppearanceStyle(
      radius: identical(radius, _unset) ? this.radius : radius as int?,
      rhythm: identical(rhythm, _unset)
          ? this.rhythm
          : rhythm as AppearanceRhythm?,
      accent: identical(accent, _unset) ? this.accent : accent as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AppearanceStyle &&
        other.radius == radius &&
        other.rhythm == rhythm &&
        other.accent == accent;
  }

  @override
  int get hashCode => Object.hash(radius, rhythm, accent);
}

/// Rules applied to a global scope or one named page.
class AppearanceLayer {
  const AppearanceLayer({
    this.style = const AppearanceStyle(),
    this.components = const {},
    this.layout = const {},
    this.orders = const {},
  });

  final AppearanceStyle style;
  final Map<String, AppearanceStyle> components;
  final Map<String, String> layout;
  final Map<String, List<String>> orders;

  bool get isEmpty =>
      style.isEmpty && components.isEmpty && layout.isEmpty && orders.isEmpty;

  AppearanceStyle styleFor(String? role) {
    return role == null ? style : components[role] ?? const AppearanceStyle();
  }

  AppearanceLayer editStyle(
    String? role,
    AppearanceStyle Function(AppearanceStyle) edit,
  ) {
    final next = edit(styleFor(role));
    if (role == null) return copyWith(style: next);
    final components = Map<String, AppearanceStyle>.of(this.components);
    if (next.isEmpty) {
      components.remove(role);
    } else {
      components[role] = next;
    }
    return copyWith(components: components);
  }

  AppearanceLayer copyWith({
    AppearanceStyle? style,
    Map<String, AppearanceStyle>? components,
    Map<String, String>? layout,
    Map<String, List<String>>? orders,
  }) {
    return AppearanceLayer(
      style: style ?? this.style,
      components: components ?? this.components,
      layout: layout ?? this.layout,
      orders: orders ?? this.orders,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AppearanceLayer &&
        other.style == style &&
        _deep.equals(other.components, components) &&
        _deep.equals(other.layout, layout) &&
        _deep.equals(other.orders, orders);
  }

  @override
  int get hashCode => Object.hash(
    style,
    _deep.hash(components),
    _deep.hash(layout),
    _deep.hash(orders),
  );
}

/// Complete appearance draft, including optional display overrides.
class AppearanceConfig {
  const AppearanceConfig({
    this.preset = 'calm',
    this.mode,
    this.brand,
    this.global = const AppearanceLayer(),
    this.pages = const {},
  });

  final String preset;
  final AppearanceMode? mode;
  final AppearanceBrand? brand;
  final AppearanceLayer global;
  final Map<String, AppearanceLayer> pages;

  AppearanceLayer layer(String? page) {
    return page == null ? global : pages[page] ?? const AppearanceLayer();
  }

  AppearanceConfig editLayer(
    String? page,
    AppearanceLayer Function(AppearanceLayer) edit,
  ) {
    final next = edit(layer(page));
    if (page == null) return copyWith(global: next);
    final pages = Map<String, AppearanceLayer>.of(this.pages);
    if (next.isEmpty) {
      pages.remove(page);
    } else {
      pages[page] = next;
    }
    return copyWith(pages: pages);
  }

  AppearanceConfig copyWith({
    String? preset,
    Object? mode = _unset,
    Object? brand = _unset,
    AppearanceLayer? global,
    Map<String, AppearanceLayer>? pages,
  }) {
    return AppearanceConfig(
      preset: preset ?? this.preset,
      mode: identical(mode, _unset) ? this.mode : mode as AppearanceMode?,
      brand: identical(brand, _unset) ? this.brand : brand as AppearanceBrand?,
      global: global ?? this.global,
      pages: pages ?? this.pages,
    );
  }

  bool get hasExplicitRules =>
      mode != null || brand != null || !global.isEmpty || pages.isNotEmpty;

  @override
  bool operator ==(Object other) {
    return other is AppearanceConfig &&
        other.preset == preset &&
        other.mode == mode &&
        other.brand == brand &&
        other.global == global &&
        _deep.equals(other.pages, pages);
  }

  @override
  int get hashCode =>
      Object.hash(preset, mode, brand, global, _deep.hash(pages));
}

/// One layout key's label and legal values.
class AppearanceLayout {
  const AppearanceLayout({required this.label, required this.choices});

  final String label;
  final Map<String, String> choices;
}

/// One reorderable scene and its slots.
class AppearanceScene {
  const AppearanceScene({
    required this.label,
    required this.page,
    required this.slots,
  });

  final String label;
  final String page;
  final Map<String, String> slots;
}

/// Immutable declaration catalog generated from design/layout-v2.json.
class AppearanceCatalog {
  AppearanceCatalog._({
    required this.defaultPreset,
    required this.compactRadiusReduction,
    required this.roleRadius,
    required this.rhythmGap,
    required this.presets,
    required this.roles,
    required this.layouts,
    required this.pages,
    required this.scenes,
    required Map<String, Map<String, List<String>>> presetOrders,
  }) : _presetOrders = presetOrders;

  factory AppearanceCatalog.fromJson(
    String layoutJson, {
    required Map<String, int> roleRadius,
    required int compactRadiusReduction,
    required Map<String, int> rhythmGap,
  }) {
    final root = jsonDecode(layoutJson) as Map<String, dynamic>;
    if (root['version'] != 2) {
      throw const FormatException('layout-v2.json 版本必须为 2');
    }
    Map<String, String> labels(Object? raw) {
      return Map<String, String>.from(raw as Map);
    }

    final roles = labels(root['roles']);
    if (!_deep.equals(roles.keys.toSet(), roleRadius.keys.toSet()) ||
        !_deep.equals(
          AppearanceRhythm.values.map((item) => item.id).toSet(),
          rhythmGap.keys.toSet(),
        )) {
      throw const FormatException('外观角色与 token 不一致');
    }
    final layouts = <String, AppearanceLayout>{};
    for (final entry in (root['layouts'] as Map).entries) {
      final value = entry.value as Map<String, dynamic>;
      layouts[entry.key as String] = AppearanceLayout(
        label: value['label'] as String,
        choices: labels(value['choices']),
      );
    }
    final scenes = <String, AppearanceScene>{};
    for (final entry in (root['scenes'] as Map).entries) {
      final value = entry.value as Map<String, dynamic>;
      scenes[entry.key as String] = AppearanceScene(
        label: value['label'] as String,
        page: value['page'] as String,
        slots: labels(value['slots']),
      );
    }
    final presetOrders = <String, Map<String, List<String>>>{};
    for (final entry in ((root['presetOrders'] as Map?) ?? const {}).entries) {
      final scenesMap = entry.value as Map<String, dynamic>;
      presetOrders[entry.key as String] = {
        for (final scene in scenesMap.entries)
          scene.key: (scene.value as List).cast<String>(),
      };
    }
    final presets = <String, Map<String, String>>{};
    for (final entry in (root['presets'] as Map).entries) {
      presets[entry.key as String] = labels(entry.value);
    }
    return AppearanceCatalog._(
      defaultPreset: root['defaultPreset'] as String,
      compactRadiusReduction: compactRadiusReduction,
      roleRadius: Map.unmodifiable(roleRadius),
      rhythmGap: Map.unmodifiable(rhythmGap),
      presets: Map.unmodifiable(presets),
      roles: Map.unmodifiable(roles),
      layouts: Map.unmodifiable(layouts),
      pages: Map.unmodifiable(labels(root['pages'])),
      scenes: Map.unmodifiable(scenes),
      presetOrders: Map.unmodifiable(presetOrders),
    );
  }

  final String defaultPreset;
  final int compactRadiusReduction;
  final Map<String, int> roleRadius;
  final Map<String, int> rhythmGap;
  final Map<String, Map<String, String>> presets;
  final Map<String, String> roles;
  final Map<String, AppearanceLayout> layouts;
  final Map<String, String> pages;
  final Map<String, AppearanceScene> scenes;
  final Map<String, Map<String, List<String>>> _presetOrders;

  Map<String, String> presetLayout(String preset) {
    return presets[preset] ?? presets[defaultPreset]!;
  }

  List<String> order(AppearanceConfig config, String scene) {
    final definition = scenes[scene];
    if (definition == null) return const [];
    final pageRules = config.pages[definition.page];
    final override = pageRules?.orders[scene];
    if (override != null) return List.unmodifiable(override);
    final preset = presets.containsKey(config.preset)
        ? config.preset
        : defaultPreset;
    final presetOrder = _presetOrders[preset]?[scene];
    if (presetOrder != null) return List.unmodifiable(presetOrder);
    return List.unmodifiable(definition.slots.keys);
  }

  AppearanceStyle resolveStyle(
    AppearanceConfig config, {
    String? page,
    String? role,
  }) {
    final scoped = config.pages[page];
    return config.global.style
        .overlay(role == null ? null : config.global.components[role])
        .overlay(scoped?.style)
        .overlay(role == null ? null : scoped?.components[role]);
  }

  Map<String, String> resolveLayout(AppearanceConfig config, {String? page}) {
    return {
      ...presetLayout(config.preset),
      ...config.global.layout,
      ...?config.pages[page]?.layout,
    };
  }

  String? layoutValue(AppearanceConfig config, String key, {String? page}) {
    return resolveLayout(config, page: page)[key];
  }

  int radiusFor(AppearanceConfig config, {String? page, String? role}) {
    final explicit = resolveStyle(config, page: page, role: role).radius;
    if (explicit != null) return explicit;
    final base = roleRadius[role ?? 'card'] ?? 0;
    final reduction = config.preset == 'compact' ? compactRadiusReduction : 0;
    return math.max(0, base - reduction);
  }

  int gapFor(AppearanceConfig config, {String? page, String? role}) {
    final rhythm =
        resolveStyle(config, page: page, role: role).rhythm ??
        (config.preset == 'compact'
            ? AppearanceRhythm.compact
            : AppearanceRhythm.regular);
    return rhythmGap[rhythm.id] ?? rhythmGap['regular']!;
  }
}

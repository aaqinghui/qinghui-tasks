// Runtime catalog built from generated design assets.
// Consumers resolve styles through AppearanceCodec and this immutable catalog.
import 'package:flutter/widgets.dart';

import '../domain/models/appearance.dart';
import 'generated/qh_appearance_catalog.dart';

/// Shared, immutable appearance catalog generated from design/layout-v2.json.
final AppearanceCatalog qhAppearanceCatalog = AppearanceCatalog.fromJson(
  qhAppearanceLayoutV2Json,
  roleRadius: qhAppearanceRoleRadius,
  compactRadiusReduction: qhAppearanceCompactRadiusReduction,
  rhythmGap: qhAppearanceRhythmGap,
);

/// Parses a normalized `#RRGGBB` appearance accent into an opaque color.
Color? qhAppearanceAccentColor(String? value) {
  if (value == null || value.length != 7 || !value.startsWith('#')) return null;
  final parsed = int.tryParse(value.substring(1), radix: 16);
  return parsed == null ? null : Color(0xFF000000 | parsed);
}

/// Exposes applied appearance rules to widgets that resolve role geometry.
class QhAppearanceScope extends InheritedWidget {
  const QhAppearanceScope({
    super.key,
    required this.config,
    this.catalog,
    this.page,
    required super.child,
  });

  final AppearanceConfig config;
  final AppearanceCatalog? catalog;
  final String? page;

  static QhAppearanceScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<QhAppearanceScope>();
  }

  /// Resolves one layout rule for the active page or the global scope.
  static String layoutOf(BuildContext context, String key, {String? page}) {
    final scope = maybeOf(context);
    final catalog = scope?.catalog ?? qhAppearanceCatalog;
    final config =
        scope?.config ?? AppearanceConfig(preset: catalog.defaultPreset);
    return catalog.layoutValue(config, key, page: page ?? scope?.page) ??
        catalog.presetLayout(catalog.defaultPreset)[key] ??
        '';
  }

  /// Resolves a scene's slot order, including preset and page overrides.
  static List<String> orderOf(BuildContext context, String scene) {
    final scope = maybeOf(context);
    final catalog = scope?.catalog ?? qhAppearanceCatalog;
    final config =
        scope?.config ?? AppearanceConfig(preset: catalog.defaultPreset);
    return catalog.order(config, scene);
  }

  bool get _compactPreset =>
      config.preset == 'compact' &&
      config.preset != (catalog ?? qhAppearanceCatalog).defaultPreset;

  /// Explicit radius or compact preset radius, otherwise `null` to keep the
  /// existing default DesignSystem geometry.
  double? radiusFor(String role, {String? page}) {
    final activeCatalog = catalog ?? qhAppearanceCatalog;
    final activePage = page ?? this.page;
    final explicit = activeCatalog
        .resolveStyle(config, page: activePage, role: role)
        .radius;
    if (explicit != null) return explicit.toDouble();
    if (!_compactPreset) return null;
    return activeCatalog
        .radiusFor(config, page: activePage, role: role)
        .toDouble();
  }

  /// Explicit rhythm gap or compact preset gap, otherwise `null`.
  double? gapFor(String role, {String? page}) {
    final activeCatalog = catalog ?? qhAppearanceCatalog;
    final activePage = page ?? this.page;
    final explicit = activeCatalog
        .resolveStyle(config, page: activePage, role: role)
        .rhythm;
    if (explicit != null) {
      return explicit == AppearanceRhythm.roomy
          ? activeCatalog.rhythmGap['roomy']!.toDouble()
          : explicit == AppearanceRhythm.compact
          ? activeCatalog.rhythmGap['compact']!.toDouble()
          : activeCatalog.rhythmGap['regular']!.toDouble();
    }
    if (!_compactPreset) return null;
    return activeCatalog
        .gapFor(config, page: activePage, role: role)
        .toDouble();
  }

  @override
  bool updateShouldNotify(QhAppearanceScope oldWidget) {
    return config != oldWidget.config ||
        page != oldWidget.page ||
        catalog != oldWidget.catalog;
  }
}

/// Applies one page's rule overrides to everything below it.
class QhAppearancePage extends StatelessWidget {
  const QhAppearancePage({super.key, required this.page, required this.child});

  final String page;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = QhAppearanceScope.maybeOf(context);
    if (scope == null || scope.page == page) return child;
    return QhAppearanceScope(
      config: scope.config,
      catalog: scope.catalog,
      page: page,
      child: child,
    );
  }
}

/// Carries a page's scope into a navigator overlay route or dialog builder.
Widget qhAppearanceOverlay(BuildContext context, Widget child) {
  final scope = QhAppearanceScope.maybeOf(context);
  if (scope == null || scope.page == null) return child;
  return QhAppearanceScope(
    config: scope.config,
    catalog: scope.catalog,
    page: scope.page,
    child: child,
  );
}

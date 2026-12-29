// ThemeData builders for light, dark, brand and system dynamic color modes.
// Token values come from generated qh_tokens.dart; accent colors stay scoped
// to the platform capability contract and never leak into page widgets.
import 'package:qinghui_tasks/design/material.dart';

import '../domain/models/appearance.dart';
import 'generated/qh_tokens.dart';
import 'qh_appearance.dart';
import 'qh_button_feedback.dart';

enum QhPaletteName {
  qinghui('清辉蓝', QhColors.qinghuiPrimary),
  ocean('海松青', QhColors.oceanPrimary),
  amber('琥珀橙', QhColors.amberPrimary),
  rose('暮云红', QhColors.rosePrimary);

  const QhPaletteName(this.label, this.color);

  final String label;
  final Color color;
}

/// Complete Material color roles supplied by an OS dynamic-color provider.
///
/// The native side returns both light and dark roles in one map so a resume or
/// configuration change can swap the whole scheme without re-seeding a single
/// accent color. Unsupported platforms return `null` and keep brand palettes.
class QhPlatformColorScheme {
  const QhPlatformColorScheme({required this.light, required this.dark});

  final Map<String, Color> light;
  final Map<String, Color> dark;

  static QhPlatformColorScheme? fromMap(Map<String, dynamic>? raw) {
    if (raw == null || raw.isEmpty) return null;
    Color? parse(String key) {
      final value = raw[key];
      if (value is int) return Color(value);
      if (value is num) return Color(value.toInt());
      return null;
    }

    Map<String, Color> read(String prefix) {
      final result = <String, Color>{};
      for (final role in const [
        'primary',
        'onPrimary',
        'primaryContainer',
        'onPrimaryContainer',
        'secondary',
        'onSecondary',
        'secondaryContainer',
        'onSecondaryContainer',
        'tertiary',
        'onTertiary',
        'tertiaryContainer',
        'onTertiaryContainer',
        'error',
        'onError',
        'errorContainer',
        'onErrorContainer',
        'background',
        'onBackground',
        'surface',
        'onSurface',
        'surfaceVariant',
        'onSurfaceVariant',
        'outline',
        'outlineVariant',
      ]) {
        final color = parse(
          '$prefix${role[0].toUpperCase()}${role.substring(1)}',
        );
        if (color != null) result[role] = color;
      }
      return result;
    }

    final light = read('light');
    final dark = read('dark');
    if (light['primary'] == null || dark['primary'] == null) return null;
    return QhPlatformColorScheme(light: light, dark: dark);
  }

  Map<String, Color> forBrightness(Brightness brightness) {
    return brightness == Brightness.dark ? dark : light;
  }
}

class QhPalette extends ThemeExtension<QhPalette> {
  const QhPalette({
    required this.ink,
    required this.primary,
    required this.primaryPressed,
    required this.primarySoft,
    required this.canvas,
    required this.surface,
    required this.muted,
    required this.mutedStrong,
    required this.line,
    required this.green,
    required this.greenSoft,
    required this.highRed,
    required this.redSoft,
    required this.amber,
    required this.amberSoft,
    required this.violet,
    required this.violetSoft,
    required this.holidayRed,
  });

  final Color ink;
  final Color primary;
  final Color primaryPressed;
  final Color primarySoft;
  final Color canvas;
  final Color surface;
  final Color muted;
  final Color mutedStrong;
  final Color line;
  final Color green;
  final Color greenSoft;
  final Color highRed;
  final Color redSoft;
  final Color amber;
  final Color amberSoft;
  final Color violet;
  final Color violetSoft;
  final Color holidayRed;

  static QhPalette of(BuildContext context) {
    return Theme.of(context).extension<QhPalette>()!;
  }

  @override
  QhPalette copyWith({
    Color? ink,
    Color? primary,
    Color? primaryPressed,
    Color? primarySoft,
    Color? canvas,
    Color? surface,
    Color? muted,
    Color? mutedStrong,
    Color? line,
    Color? green,
    Color? greenSoft,
    Color? highRed,
    Color? redSoft,
    Color? amber,
    Color? amberSoft,
    Color? violet,
    Color? violetSoft,
    Color? holidayRed,
  }) {
    return QhPalette(
      ink: ink ?? this.ink,
      primary: primary ?? this.primary,
      primaryPressed: primaryPressed ?? this.primaryPressed,
      primarySoft: primarySoft ?? this.primarySoft,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      muted: muted ?? this.muted,
      mutedStrong: mutedStrong ?? this.mutedStrong,
      line: line ?? this.line,
      green: green ?? this.green,
      greenSoft: greenSoft ?? this.greenSoft,
      highRed: highRed ?? this.highRed,
      redSoft: redSoft ?? this.redSoft,
      amber: amber ?? this.amber,
      amberSoft: amberSoft ?? this.amberSoft,
      violet: violet ?? this.violet,
      violetSoft: violetSoft ?? this.violetSoft,
      holidayRed: holidayRed ?? this.holidayRed,
    );
  }

  @override
  QhPalette lerp(ThemeExtension<QhPalette>? other, double t) {
    if (other is! QhPalette) return this;
    return QhPalette(
      ink: Color.lerp(ink, other.ink, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryPressed: Color.lerp(primaryPressed, other.primaryPressed, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      mutedStrong: Color.lerp(mutedStrong, other.mutedStrong, t)!,
      line: Color.lerp(line, other.line, t)!,
      green: Color.lerp(green, other.green, t)!,
      greenSoft: Color.lerp(greenSoft, other.greenSoft, t)!,
      highRed: Color.lerp(highRed, other.highRed, t)!,
      redSoft: Color.lerp(redSoft, other.redSoft, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      amberSoft: Color.lerp(amberSoft, other.amberSoft, t)!,
      violet: Color.lerp(violet, other.violet, t)!,
      violetSoft: Color.lerp(violetSoft, other.violetSoft, t)!,
      holidayRed: Color.lerp(holidayRed, other.holidayRed, t)!,
    );
  }
}

abstract final class QhTheme {
  static ThemeData light({
    QhPaletteName palette = QhPaletteName.qinghui,
    Color? accentColor,
    AppearanceConfig? appearance,
    Map<String, Color>? platformColors,
  }) {
    return _build(
      palette,
      Brightness.light,
      accentColor: accentColor,
      appearance: appearance,
      platformColors: platformColors,
    );
  }

  static ThemeData dark({
    QhPaletteName palette = QhPaletteName.qinghui,
    Color? accentColor,
    AppearanceConfig? appearance,
    Map<String, Color>? platformColors,
  }) {
    return _build(
      palette,
      Brightness.dark,
      accentColor: accentColor,
      appearance: appearance,
      platformColors: platformColors,
    );
  }

  static ThemeData _build(
    QhPaletteName name,
    Brightness brightness, {
    Color? accentColor,
    AppearanceConfig? appearance,
    Map<String, Color>? platformColors,
  }) {
    final dark = brightness == Brightness.dark;
    final compactPreset =
        appearance?.preset == 'compact' &&
        appearance!.preset != qhAppearanceCatalog.defaultPreset;
    double radius(String role, double fallback) {
      if (appearance == null) return fallback;
      final explicit = qhAppearanceCatalog
          .resolveStyle(appearance, role: role)
          .radius;
      if (explicit != null) return explicit.toDouble();
      if (compactPreset) {
        return qhAppearanceCatalog.radiusFor(appearance, role: role).toDouble();
      }
      return fallback;
    }

    final seed = _seed(name);
    final platformScheme = platformColors == null
        ? null
        : _schemeFromPlatform(platformColors, brightness);
    final accentScheme = accentColor == null
        ? null
        : ColorScheme.fromSeed(seedColor: accentColor, brightness: brightness);
    Color pressed(Color value) =>
        Color.lerp(value, Colors.black, dark ? 0.10 : 0.16)!;
    final brandColors = dark
        ? QhPalette(
            ink: QhColors.darkInk,
            primary: accentScheme?.primary ?? seed.darkPrimary,
            primaryPressed: pressed(accentScheme?.primary ?? seed.darkPrimary),
            primarySoft: accentScheme?.primaryContainer ?? seed.darkSoft,
            canvas: QhColors.darkCanvas,
            surface: QhColors.darkSurface,
            muted: QhColors.darkMuted,
            mutedStrong: QhColors.darkMutedStrong,
            line: QhColors.darkLine,
            green: QhColors.darkGreen,
            greenSoft: QhColors.darkGreenSoft,
            highRed: QhColors.darkHighRed,
            redSoft: QhColors.darkRedSoft,
            amber: QhColors.darkAmber,
            amberSoft: QhColors.darkAmberSoft,
            violet: QhColors.darkViolet,
            violetSoft: QhColors.darkVioletSoft,
            holidayRed: QhColors.darkHolidayRed,
          )
        : QhPalette(
            ink: QhColors.lightInk,
            primary: accentScheme?.primary ?? seed.lightPrimary,
            primaryPressed: pressed(accentScheme?.primary ?? seed.lightPrimary),
            primarySoft: accentScheme?.primaryContainer ?? seed.lightSoft,
            canvas: QhColors.lightCanvas,
            surface: QhColors.lightSurface,
            muted: QhColors.lightMuted,
            mutedStrong: QhColors.lightMutedStrong,
            line: QhColors.lightLine,
            green: QhColors.lightGreen,
            greenSoft: QhColors.lightGreenSoft,
            highRed: QhColors.lightHighRed,
            redSoft: QhColors.lightRedSoft,
            amber: QhColors.lightAmber,
            amberSoft: QhColors.lightAmberSoft,
            violet: QhColors.lightViolet,
            violetSoft: QhColors.lightVioletSoft,
            holidayRed: QhColors.lightHolidayRed,
          );
    final colors = platformScheme == null
        ? brandColors
        : _paletteFromPlatform(platformScheme, brandColors, accentScheme);

    final baseScheme =
        platformScheme ??
        accentScheme ??
        ColorScheme.fromSeed(seedColor: colors.primary, brightness: brightness);
    final scheme = baseScheme.copyWith(
      primary: colors.primary,
      onPrimary: accentScheme?.onPrimary ?? baseScheme.onPrimary,
      primaryContainer: colors.primarySoft,
      onPrimaryContainer:
          accentScheme?.onPrimaryContainer ?? baseScheme.onPrimaryContainer,
      surface: colors.surface,
      onSurface: colors.ink,
      onSurfaceVariant: colors.mutedStrong,
      outline: colors.line,
      outlineVariant: colors.line,
      error: colors.highRed,
      errorContainer: colors.redSoft,
    );

    final textTheme = _textTheme(
      colors,
    ).apply(bodyColor: colors.ink, displayColor: colors.ink);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.canvas,
      fontFamily: null,
      splashFactory: InkSparkle.splashFactory,
      textTheme: textTheme,
      extensions: [colors],
      dividerColor: colors.line,
      dividerTheme: DividerThemeData(color: colors.line, thickness: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle:
            appearance != null &&
            qhAppearanceCatalog.resolveLayout(appearance)['title'] == 'centre',
        toolbarHeight: QhControl.topBarHeight,
        titleTextStyle: textTheme.headlineMedium,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: colors.line, width: 1)),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius('card', QhRadii.section)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: QhSpacing.md,
          vertical: QhSpacing.sm,
        ),
        hintStyle: textTheme.bodyLarge?.copyWith(color: colors.muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius('input', QhRadii.input)),
          borderSide: BorderSide(color: colors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius('input', QhRadii.input)),
          borderSide: BorderSide(color: colors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius('input', QhRadii.input)),
          borderSide: BorderSide(
            color: colors.primary,
            width: QhControl.inputFocusStroke,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, QhControl.minTouch),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              radius('button', QhRadii.button),
            ),
          ),
          textStyle: textTheme.labelLarge,
        ).copyWith(backgroundBuilder: qhButtonLayer),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, QhControl.minTouch),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              radius('button', QhRadii.button),
            ),
          ),
          textStyle: textTheme.labelLarge,
        ).copyWith(backgroundBuilder: qhButtonLayer),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, QhControl.minTouch),
          side: BorderSide(color: colors.line),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              radius('button', QhRadii.button),
            ),
          ),
          textStyle: textTheme.labelLarge,
        ).copyWith(backgroundBuilder: qhButtonLayer),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(QhControl.minTouch),
          foregroundColor: colors.ink,
        ).copyWith(backgroundBuilder: qhIconButtonLayer),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        modalBackgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radius('sheet', QhRadii.sheet)),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: Colors.white,
        elevation: 6,
        focusElevation: 6,
        hoverElevation: 8,
        highlightElevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius('fab', QhRadii.fab)),
        ),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        width: QhControl.drawerWidth,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(
            right: Radius.circular(radius('drawer', QhRadii.drawer)),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius('dialog', QhRadii.xl)),
        ),
      ),
      // PopupMenuButton and MenuAnchor consume separate Material themes.
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.line),
          borderRadius: BorderRadius.circular(radius('menu', QhRadii.menu)),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(4),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius('menu', QhRadii.menu)),
            ),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return null;
          return states.contains(WidgetState.selected)
              ? Color.lerp(colors.primary, colors.primarySoft, 0.24)
              : Color.lerp(colors.line, colors.muted, 0.25);
        }),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? null : Colors.white,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      // Generic messages clear both the bottom bar and FAB.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.surface,
        elevation: 4,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: colors.ink),
        actionTextColor: colors.primary,
        disabledActionTextColor: colors.muted,
        actionBackgroundColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.line),
          borderRadius: BorderRadius.circular(radius('feedback', QhRadii.md)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        elevation: 0,
        height: QhControl.bottomBarHeight,
        indicatorColor: colors.primarySoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
            color: selected ? colors.primary : colors.mutedStrong,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(
            color: states.contains(WidgetState.selected)
                ? colors.primary
                : colors.mutedStrong,
          );
        }),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.primary,
        selectionColor: colors.primary.withValues(alpha: 0.22),
        selectionHandleColor: colors.primary,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: colors.primary),
    );
  }

  static ColorScheme _schemeFromPlatform(
    Map<String, Color> roles,
    Brightness brightness,
  ) {
    Color role(String key, Color fallback) => roles[key] ?? fallback;
    final base = ColorScheme.fromSeed(
      seedColor: role('primary', Colors.blue),
      brightness: brightness,
    );
    return base.copyWith(
      primary: role('primary', base.primary),
      onPrimary: role('onPrimary', base.onPrimary),
      primaryContainer: role('primaryContainer', base.primaryContainer),
      onPrimaryContainer: role('onPrimaryContainer', base.onPrimaryContainer),
      secondary: role('secondary', base.secondary),
      onSecondary: role('onSecondary', base.onSecondary),
      secondaryContainer: role('secondaryContainer', base.secondaryContainer),
      onSecondaryContainer: role(
        'onSecondaryContainer',
        base.onSecondaryContainer,
      ),
      tertiary: role('tertiary', base.tertiary),
      onTertiary: role('onTertiary', base.onTertiary),
      tertiaryContainer: role('tertiaryContainer', base.tertiaryContainer),
      onTertiaryContainer: role(
        'onTertiaryContainer',
        base.onTertiaryContainer,
      ),
      error: role('error', base.error),
      onError: role('onError', base.onError),
      errorContainer: role('errorContainer', base.errorContainer),
      onErrorContainer: role('onErrorContainer', base.onErrorContainer),
      surface: role('surface', role('background', base.surface)),
      onSurface: role('onSurface', role('onBackground', base.onSurface)),
      surfaceContainerHighest: role(
        'surfaceVariant',
        base.surfaceContainerHighest,
      ),
      onSurfaceVariant: role('onSurfaceVariant', base.onSurfaceVariant),
      outline: role('outline', base.outline),
      outlineVariant: role('outlineVariant', base.outlineVariant),
    );
  }

  static QhPalette _paletteFromPlatform(
    ColorScheme scheme,
    QhPalette brand,
    ColorScheme? accentScheme,
  ) {
    final primary = accentScheme?.primary ?? scheme.primary;
    final primarySoft =
        accentScheme?.primaryContainer ?? scheme.primaryContainer;
    final dark = scheme.brightness == Brightness.dark;
    final primaryPressed = Color.lerp(
      primary,
      Colors.black,
      dark ? 0.10 : 0.16,
    )!;
    return QhPalette(
      ink: scheme.onSurface,
      primary: primary,
      primaryPressed: primaryPressed,
      primarySoft: primarySoft,
      canvas: scheme.surface,
      surface: scheme.surface,
      muted: scheme.onSurfaceVariant.withValues(alpha: 0.72),
      mutedStrong: scheme.onSurfaceVariant,
      line: scheme.outlineVariant,
      green: scheme.secondary,
      greenSoft: scheme.secondaryContainer,
      highRed: scheme.error,
      redSoft: scheme.errorContainer,
      amber: scheme.tertiary,
      amberSoft: scheme.tertiaryContainer,
      violet: brand.violet,
      violetSoft: brand.violetSoft,
      holidayRed: scheme.error,
    );
  }

  static TextTheme _textTheme(QhPalette colors) {
    TextStyle style(
      double size,
      double lineHeight,
      int weight, {
      Color? color,
    }) {
      return TextStyle(
        fontSize: size,
        height: lineHeight / size,
        fontWeight: FontWeight.values[(weight ~/ 100) - 1],
        color: color ?? colors.ink,
      );
    }

    return TextTheme(
      displayLarge: style(28, 34, 700),
      displayMedium: style(24, 30, 700),
      headlineLarge: style(21, 27, 700),
      headlineMedium: style(21, 27, 700),
      headlineSmall: style(21, 27, 700),
      titleLarge: style(19, 25, 600),
      titleMedium: style(16, 22, 600),
      titleSmall: style(14, 20, 600),
      bodyLarge: style(15, 22, 400),
      bodyMedium: style(13.5, 19, 400),
      bodySmall: style(12, 17, 400),
      labelLarge: style(13, 18, 500),
      labelMedium: style(11, 15, 500),
      labelSmall: style(11, 15, 500),
    );
  }

  static _Seed _seed(QhPaletteName name) {
    return switch (name) {
      QhPaletteName.qinghui => const _Seed(
        QhColors.qinghuiPrimary,
        QhColors.qinghuiPrimary,
        QhColors.qinghuiPressed,
        QhColors.qinghuiSoftLight,
        QhColors.qinghuiSoftDark,
      ),
      QhPaletteName.ocean => const _Seed(
        QhColors.oceanPrimary,
        QhColors.oceanPrimary,
        QhColors.oceanPressed,
        QhColors.oceanSoftLight,
        QhColors.oceanSoftDark,
      ),
      QhPaletteName.amber => const _Seed(
        QhColors.amberPrimary,
        QhColors.amberPrimary,
        QhColors.amberPressed,
        QhColors.amberSoftLight,
        QhColors.amberSoftDark,
      ),
      QhPaletteName.rose => const _Seed(
        QhColors.rosePrimary,
        QhColors.rosePrimary,
        QhColors.rosePressed,
        QhColors.roseSoftLight,
        QhColors.roseSoftDark,
      ),
    };
  }
}

class _Seed {
  const _Seed(
    this.lightPrimary,
    this.darkPrimary,
    this.pressed,
    this.lightSoft,
    this.darkSoft,
  );

  final Color lightPrimary;
  final Color darkPrimary;
  final Color pressed;
  final Color lightSoft;
  final Color darkSoft;
}

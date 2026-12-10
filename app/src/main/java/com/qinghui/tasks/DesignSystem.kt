package com.qinghui.tasks

import android.app.Activity
import android.os.Build
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import com.qinghui.tasks.appearance.AppearanceCatalog
import com.qinghui.tasks.appearance.AppearanceConfig
import com.qinghui.tasks.appearance.QhAppearanceRoot
import com.qinghui.tasks.appearance.QhResolvedAppearance
import com.qinghui.tasks.appearance.withAppearance
import com.qinghui.tasks.design.QhMotion
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing

/*
 * Theme bridge between the shared appearance config and Material 3: semantic colors, typography,
 * shapes, the scaled density used by the text-size setting, and system-bar icon appearance.
 *
 * design/tokens.json is the token source; the appearance config may override accents per
 * page/scene, so components must read LocalQinghuiColors instead of hardcoding palette seeds.
 * Harmony mirror: harmony/entry/src/main/ets/theme/QinghuiTheme.ets; contract:
 * docs/CROSS_PLATFORM_UI.md.
 */
@Immutable
internal data class QinghuiColors(
    val ink: Color,
    val blue: Color,
    val bluePressed: Color,
    val blueSoft: Color,
    val canvas: Color,
    val surface: Color,
    val muted: Color,
    val mutedStrong: Color,
    val line: Color,
    val green: Color,
    val greenSoft: Color,
    val highRed: Color,
    val holidayRed: Color,
    val redSoft: Color,
    val amber: Color,
    val amberSoft: Color,
    val violet: Color,
    val violetSoft: Color,
)

private data class PaletteSeed(
    val primary: Color,
    val pressed: Color,
    val softLight: Color,
    val softDark: Color,
)

private fun paletteSeed(palette: ThemePalette): PaletteSeed = when (palette) {
    ThemePalette.Qinghui -> PaletteSeed(
        primary = Color(0xFF4D6EF5),
        pressed = Color(0xFF3D5DDC),
        softLight = Color(0xFFEDF1FF),
        softDark = Color(0xFF232C4C),
    )
    ThemePalette.Ocean -> PaletteSeed(
        primary = Color(0xFF0F7C83),
        pressed = Color(0xFF08656B),
        softLight = Color(0xFFE1F4F3),
        softDark = Color(0xFF163434),
    )
    ThemePalette.Amber -> PaletteSeed(
        primary = Color(0xFFB86A18),
        pressed = Color(0xFF96530E),
        softLight = Color(0xFFFFF1DF),
        softDark = Color(0xFF3A2B1B),
    )
    ThemePalette.Rose -> PaletteSeed(
        primary = Color(0xFFC65567),
        pressed = Color(0xFFA64050),
        softLight = Color(0xFFFFECEF),
        softDark = Color(0xFF3C2228),
    )
}

internal val ThemePalette.brandSwatch: Color get() = paletteSeed(this).primary

internal fun semanticColors(palette: ThemePalette, dark: Boolean): QinghuiColors {
    val seed = paletteSeed(palette)
    return if (dark) {
        QinghuiColors(
            ink = Color(0xFFE7EBF5),
            blue = seed.primary.copy(alpha = 0.92f),
            bluePressed = seed.pressed,
            blueSoft = seed.softDark,
            canvas = Color(0xFF0E1118),
            surface = Color(0xFF171B24),
            muted = Color(0xFF929CB1),
            mutedStrong = Color(0xFFBCC5D5),
            line = Color(0xFF2A3040),
            green = Color(0xFF66C7AB),
            greenSoft = Color(0xFF17362E),
            highRed = Color(0xFFFF8F8C),
            holidayRed = Color(0xFFFF9A96),
            redSoft = Color(0xFF3B2022),
            amber = Color(0xFFF0B65A),
            amberSoft = Color(0xFF3B2E1A),
            violet = Color(0xFFA99AF0),
            violetSoft = Color(0xFF2D2943),
        )
    } else {
        QinghuiColors(
            ink = Color(0xFF182033),
            blue = seed.primary,
            bluePressed = seed.pressed,
            blueSoft = seed.softLight,
            canvas = Color(0xFFF7F8FB),
            surface = Color.White,
            muted = Color(0xFF8B93A7),
            mutedStrong = Color(0xFF6F778A),
            line = Color(0xFFE8EBF2),
            green = Color(0xFF4FAF91),
            greenSoft = Color(0xFFEAF7F2),
            highRed = Color(0xFFE26966),
            holidayRed = Color(0xFFC43D3A),
            redSoft = Color(0xFFFFF1F0),
            amber = Color(0xFFE0A23E),
            amberSoft = Color(0xFFFFF7E8),
            violet = Color(0xFF7B6DD8),
            violetSoft = Color(0xFFF1EFFF),
        )
    }
}

// Dynamic color keeps the neutral surfaces but borrows accents from the system scheme.
internal fun QinghuiColors.withMaterialAccents(
    materialScheme: androidx.compose.material3.ColorScheme,
): QinghuiColors = copy(
    ink = materialScheme.onBackground,
    blue = materialScheme.primary,
    bluePressed = materialScheme.onPrimaryContainer,
    blueSoft = materialScheme.primaryContainer,
    canvas = materialScheme.background,
    surface = materialScheme.surface,
    muted = materialScheme.onSurfaceVariant.copy(alpha = 0.72f),
    mutedStrong = materialScheme.onSurfaceVariant,
    line = materialScheme.outlineVariant,
    green = materialScheme.secondary,
    greenSoft = materialScheme.secondaryContainer,
    highRed = materialScheme.error,
    holidayRed = materialScheme.error,
    redSoft = materialScheme.errorContainer,
    amber = materialScheme.tertiary,
    amberSoft = materialScheme.tertiaryContainer,
)

internal val LocalQinghuiColors = compositionLocalOf {
    semanticColors(ThemePalette.Qinghui, dark = false)
}

internal val Ink: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.ink

internal val Blue: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.blue

internal val BluePressed: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.bluePressed

internal val BlueSoft: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.blueSoft

internal val Canvas: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.canvas

internal val Surface: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.surface

internal val Muted: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.muted

internal val MutedStrong: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.mutedStrong

internal val Line: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.line

internal val Green: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.green

internal val GreenSoft: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.greenSoft

internal val HighRed: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.highRed

internal val HolidayRed: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.holidayRed

internal val RedSoft: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.redSoft

internal val Amber: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.amber

internal val AmberSoft: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.amberSoft

internal val Violet: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.violet

internal val VioletSoft: Color
    @Composable
    @ReadOnlyComposable
    get() = LocalQinghuiColors.current.violetSoft

internal val ControlSurface: Color
    @Composable
    @ReadOnlyComposable
    get() = MaterialTheme.colorScheme.surfaceContainerHigh

internal object QinghuiSpacing {
    val xxs = QhSpacing.xxs
    val xs = QhSpacing.xs
    val sm = QhSpacing.sm
    val md = QhSpacing.md
    val lg = QhSpacing.lg
    val xl = QhSpacing.xl
    val xxl = QhSpacing.xxl
}

internal object QinghuiMotion {
    const val Press = QhMotion.Press
    const val Quick = QhMotion.Quick
    const val Standard = QhMotion.Standard
    const val Emphasized = QhMotion.Emphasized
    const val Sheet = QhMotion.Sheet
}

private fun lightScheme(colors: QinghuiColors) = lightColorScheme(
    primary = colors.blue,
    onPrimary = Color.White,
    primaryContainer = colors.blueSoft,
    onPrimaryContainer = colors.bluePressed,
    secondary = colors.green,
    onSecondary = Color.White,
    secondaryContainer = colors.greenSoft,
    onSecondaryContainer = Color(0xFF236B58),
    tertiary = colors.amber,
    onTertiary = Color.White,
    tertiaryContainer = colors.amberSoft,
    onTertiaryContainer = Color(0xFF745018),
    background = colors.canvas,
    onBackground = colors.ink,
    surface = colors.surface,
    onSurface = colors.ink,
    onSurfaceVariant = colors.mutedStrong,
    outline = colors.line,
    outlineVariant = colors.line,
    error = colors.highRed,
    onError = Color.White,
    errorContainer = colors.redSoft,
    onErrorContainer = Color(0xFF8C302E),
)

private fun darkScheme(colors: QinghuiColors) = darkColorScheme(
    primary = colors.blue,
    onPrimary = Color(0xFF0B132B),
    primaryContainer = colors.blueSoft,
    onPrimaryContainer = Color(0xFFDDE3FF),
    secondary = colors.green,
    onSecondary = Color(0xFF07251D),
    secondaryContainer = colors.greenSoft,
    onSecondaryContainer = Color(0xFFC5F6E7),
    tertiary = colors.amber,
    onTertiary = Color(0xFF2A1B05),
    tertiaryContainer = colors.amberSoft,
    onTertiaryContainer = Color(0xFFFFE2AF),
    background = colors.canvas,
    onBackground = colors.ink,
    surface = colors.surface,
    onSurface = colors.ink,
    onSurfaceVariant = colors.mutedStrong,
    outline = colors.line,
    outlineVariant = colors.line,
    error = colors.highRed,
    onError = Color(0xFF3B0908),
    errorContainer = colors.redSoft,
    onErrorContainer = Color(0xFFFFDAD8),
)

private fun ColorScheme.withNeutralContainers(): ColorScheme = copy(
    surfaceVariant = lerp(surface, outline, 0.36f),
    surfaceContainerLowest = surface,
    surfaceContainerLow = lerp(surface, outline, 0.12f),
    surfaceContainer = lerp(surface, outline, 0.22f),
    surfaceContainerHigh = lerp(surface, outline, 0.32f),
    surfaceContainerHighest = lerp(surface, outline, 0.42f),
)

internal fun themeColorScheme(palette: ThemePalette, dark: Boolean): ColorScheme =
    (if (dark) darkScheme(semanticColors(palette, dark = true))
    else lightScheme(semanticColors(palette, dark = false))).withNeutralContainers()

private val QinghuiTypography = Typography(
    headlineLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 28.sp,
        lineHeight = 34.sp,
        letterSpacing = (-0.3).sp,
    ),
    headlineMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 24.sp,
        lineHeight = 30.sp,
        letterSpacing = (-0.2).sp,
    ),
    headlineSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 21.sp,
        lineHeight = 27.sp,
        letterSpacing = (-0.15).sp,
    ),
    titleLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 19.sp,
        lineHeight = 25.sp,
    ),
    titleMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 16.sp,
        lineHeight = 22.sp,
    ),
    titleSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 14.sp,
        lineHeight = 20.sp,
    ),
    bodyLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 15.sp,
        lineHeight = 22.sp,
    ),
    bodyMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 13.5.sp,
        lineHeight = 19.sp,
    ),
    bodySmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 12.sp,
        lineHeight = 17.sp,
    ),
    labelLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 13.sp,
        lineHeight = 18.sp,
    ),
    labelMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        lineHeight = 15.sp,
    ),
    labelSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        lineHeight = 15.sp,
    ),
)

private val QinghuiShapes = Shapes(
    extraSmall = RoundedCornerShape(QhRadius.sm),
    small = RoundedCornerShape(QhRadius.md),
    medium = RoundedCornerShape(QhRadius.lg),
    large = RoundedCornerShape(QhRadius.xl),
    extraLarge = RoundedCornerShape(QhRadius.pill),
)

// Remembers the real density so nested theme calls do not multiply the user's font scale.
private val LocalQhUnscaledDensity = compositionLocalOf<Density?> { null }

@Composable
internal fun QinghuiTheme(
    themeMode: ThemeMode,
    palette: ThemePalette,
    textSize: AppTextSize,
    dynamicColor: Boolean,
    appearance: AppearanceConfig = AppearanceConfig(),
    preview: Boolean = false,
    content: @Composable () -> Unit,
) {
    val systemDark = isSystemInDarkTheme()
    val dark = when (themeMode) {
        ThemeMode.System -> systemDark
        ThemeMode.Light -> false
        ThemeMode.Dark -> true
    }
    val view = LocalView.current
    if (!preview && !view.isInEditMode) {
        SideEffect {
            // Icon contrast follows the resolved dark mode, not the raw system theme setting.
            val window = (view.context as? Activity)?.window ?: return@SideEffect
            WindowCompat.getInsetsController(window, view).apply {
                isAppearanceLightStatusBars = !dark
                isAppearanceLightNavigationBars = !dark
            }
        }
    }
    val context = LocalContext.current
    val density = LocalQhUnscaledDensity.current ?: LocalDensity.current
    // Font scale is applied through LocalDensity so both explicit sp and Material Typography scale.
    val scaledDensity = remember(density, textSize) {
        Density(
            density = density.density,
            fontScale = density.fontScale * textSize.scale,
        )
    }
    val supportDynamicColor = dynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    val materialScheme = remember(context, supportDynamicColor, dark, palette) {
        when {
            supportDynamicColor && dark -> dynamicDarkColorScheme(context)
            supportDynamicColor -> dynamicLightColorScheme(context)
            else -> themeColorScheme(palette, dark)
        }
    }
    val baseColors = remember(palette, dark, supportDynamicColor, materialScheme) {
        semanticColors(palette, dark).let { colors ->
            if (supportDynamicColor) colors.withMaterialAccents(materialScheme) else colors
        }
    }
    val resolved = remember(context, appearance.global, appearance.pages, appearance.preset, baseColors, materialScheme) {
        QhResolvedAppearance(appearance, AppearanceCatalog.get(context), baseColors, materialScheme)
    }
    val globalAccent = resolved.global.accent
    val colors = remember(baseColors, globalAccent) { baseColors.withAppearance(globalAccent) }
    val scheme = remember(materialScheme, globalAccent) { materialScheme.withAppearance(globalAccent) }
    CompositionLocalProvider(
        LocalQinghuiColors provides colors,
        LocalContentColor provides colors.ink,
        LocalQhUnscaledDensity provides density,
        LocalDensity provides scaledDensity,
    ) {
        MaterialTheme(colorScheme = scheme, typography = QinghuiTypography, shapes = QinghuiShapes) {
            QhAppearanceRoot(resolved, content)
        }
    }
}

@Composable
internal fun Modifier.pressScale(
    interactionSource: MutableInteractionSource,
    pressedScale: Float = 0.96f,
    enabled: Boolean = true,
): Modifier {
    val pressed by interactionSource.collectIsPressedAsState()
    // Spring press feedback stays consistent across roles instead of relying on ripple indications.
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) pressedScale else 1f,
        animationSpec = spring(
            dampingRatio = 0.72f,
            stiffness = 720f,
        ),
        label = "press-scale",
    )
    return graphicsLayer {
        scaleX = scale
        scaleY = scale
    }
}

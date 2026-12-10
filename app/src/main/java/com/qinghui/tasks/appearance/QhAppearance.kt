// Resolved appearance scope. Rules inherit preset → global → global role → page → page role;
// QhAppearancePage provides page styles/colors to a subtree, and qhStyle/qhLayout/qhOrder read
// them. The root resolves each page once so rows only look up immutable values.
// Large-font layout switches are not one threshold: most use QhControlPolicy.largeFontScale,
// while matrix sections uses a local 1.75 font scale. The bottom menu is layout-only.
// Contract: docs/android/APPEARANCE_V2.md. Harmony mirror: theme/AppearanceTheme.ets and
// components/QhAppearanceScope.ets.
package com.qinghui.tasks.appearance

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.LocalQinghuiColors
import com.qinghui.tasks.QinghuiColors
import com.qinghui.tasks.design.QhMinTextContrast
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.qhContrastRatio
import com.qinghui.tasks.interaction.QhControlPolicy
import java.util.Locale

internal enum class QhRole {
    Button, Icon, Fab, Top, Nav, Heading, Input, Segment, Chip, Check, Radio, Toggle, Card,
    Row, Menu, Sheet, Dialog, Feedback, Progress, Empty, Date, Time, Event, Quadrant, Column,
    Drawer, Widget, Line;

    val id = name.lowercase(Locale.ROOT)
}

internal enum class QhLayout(val default: String) {
    Title("leading"), Nav("stack"), Actions("bottom"), Menupos("anchor"), Options("chips"),
    Month("centre"), Matrix("grid"), Board("lanes"), Search("tabs"), Timeline("regular"),
    Divider("none"), Dialog("inline"), Quick("wide");

    val id = name.lowercase(Locale.ROOT)
}

@Immutable
internal data class QhAccent(val fill: Color, val onFill: Color, val emphasis: Color, val soft: Color)

// Darken/lighten against both canvas and the soft surface until text contrast passes; onFill
// picks black or white for the fill.
internal fun appearanceAccent(hex: String, colors: QinghuiColors): QhAccent {
    val fill = Color(0xFF000000 or hex.substring(1).toLong(16))
    val onFill = if (qhContrastRatio(Color.White, fill) >= QhMinTextContrast) Color.White else Color.Black
    val soft = fill.copy(alpha = 0.12f).compositeOver(colors.surface)
    // Choose the closest shade readable against each neutral surface.
    var emphasis = fill
    for (step in 1..16) {
        if (qhContrastRatio(emphasis, soft) >= QhMinTextContrast &&
            qhContrastRatio(emphasis, colors.canvas) >= QhMinTextContrast
        ) break
        emphasis = lerp(fill, colors.ink, step / 16f)
    }
    return QhAccent(fill, onFill, emphasis, soft)
}

internal fun QinghuiColors.withAppearance(accent: QhAccent?): QinghuiColors =
    if (accent == null) this else copy(blue = accent.emphasis, bluePressed = accent.emphasis, blueSoft = accent.soft)

internal fun ColorScheme.withAppearance(accent: QhAccent?): ColorScheme =
    if (accent == null) this else copy(
        primary = accent.fill,
        onPrimary = accent.onFill,
        primaryContainer = accent.soft,
        onPrimaryContainer = accent.emphasis,
    )

@Immutable
internal data class QhControlAppearance(
    val radius: Dp? = null,
    val rhythm: AppearanceRhythm = AppearanceRhythm.Regular,
    val accent: QhAccent? = null,
    val customRadius: Boolean = false,
    val gap: Dp = 10.dp,
    private val regularGap: Dp = gap,
) {
    fun corner(default: Dp): Dp = radius ?: default

    fun shape(default: Dp): RoundedCornerShape = RoundedCornerShape(corner(default))

    fun space(default: Dp): Dp = (default + gap - regularGap).coerceAtLeast(0.dp)
}

@Immutable
internal class QhPageAppearance(
    val accent: QhAccent?,
    val styles: Map<QhRole, QhControlAppearance>,
    val layouts: Map<String, String>,
    val orders: Map<String, List<String>>,
    val explicitMonthAlignment: String?,
)

@Immutable
internal class QhResolvedAppearance(
    config: AppearanceConfig,
    val catalog: AppearanceCatalog,
    val baseColors: QinghuiColors,
    val baseScheme: ColorScheme,
) {
    private val accents = mutableMapOf<String, QhAccent>()
    private val compact = config.preset == "compact"
    private val fallbackRhythm = if (compact) AppearanceRhythm.Compact else AppearanceRhythm.Regular

    private fun String?.resolvedAccent() = this?.let { accents.getOrPut(it) { appearanceAccent(it, baseColors) } }

    // Resolve once per config change and cache accents by hex.
    private fun resolve(config: AppearanceConfig, page: String?): QhPageAppearance = QhPageAppearance(
        accent = config.style(page).accent.resolvedAccent(),
        styles = QhRole.entries.associateWith { role ->
            val style = config.style(page, role.id)
            QhControlAppearance(
                customRadius = style.radius != null,
                radius = catalog.tokens.radius(role.id, config.preset, style.radius).dp,
                rhythm = style.rhythm ?: fallbackRhythm,
                accent = style.accent.resolvedAccent(),
                gap = catalog.tokens.gap(config.preset, style.rhythm).dp,
                regularGap = catalog.tokens.rhythmGap.getValue(AppearanceRhythm.Regular.id).dp,
            )
        },
        layouts = config.layout(catalog, page),
        explicitMonthAlignment = config.pages[page]?.layout?.get("month") ?: config.global.layout["month"],
        orders = catalog.scenes.filterValues { it.page == page }
            .mapValues { (scene, _) -> config.order(catalog, scene) },
    )

    val global = resolve(config, null)
    val pages = catalog.pages.keys.associateWith { resolve(config, it) }
}

internal val LocalQhResolvedAppearance = compositionLocalOf<QhResolvedAppearance?> { null }
private val LocalQhPageAppearance = compositionLocalOf<QhPageAppearance?> { null }
private val DefaultControl = QhControlAppearance()

@Composable
@ReadOnlyComposable
internal fun qhStyle(role: QhRole): QhControlAppearance =
    (LocalQhPageAppearance.current ?: LocalQhResolvedAppearance.current?.global)?.styles?.get(role) ?: DefaultControl

@Composable
@ReadOnlyComposable
internal fun qhAccent(role: QhRole): Color = qhStyle(role).accent?.emphasis ?: Blue

@Composable
@ReadOnlyComposable
internal fun qhAccentSoft(role: QhRole): Color = qhStyle(role).accent?.soft ?: BlueSoft

@Composable
@ReadOnlyComposable
internal fun qhLayout(key: QhLayout): String =
    (LocalQhPageAppearance.current ?: LocalQhResolvedAppearance.current?.global)?.layouts?.get(key.id) ?: key.default

@Composable
@ReadOnlyComposable
internal fun qhOrder(scene: String, fallback: List<String> = emptyList()): List<String> {
    val resolved = LocalQhResolvedAppearance.current ?: return fallback
    val page = resolved.catalog.scenes.getValue(scene).page
    return resolved.pages.getValue(page).orders.getValue(scene)
}

@Composable
internal fun QhAppearanceScene(scene: String, content: @Composable () -> Unit) {
    val resolved = LocalQhResolvedAppearance.current
    val page = resolved?.catalog?.scenes?.getValue(scene)?.page
    QhAppearancePage(page, content)
}

@Composable
internal fun QhAppearancePage(page: String?, content: @Composable () -> Unit) {
    val resolved = LocalQhResolvedAppearance.current
    if (resolved == null) {
        content()
        return
    }
    // Only swap the page scope when the page actually changes, avoiding nested theme churn.
    val next = if (page == null) resolved.global else resolved.pages.getValue(page)
    val current = LocalQhPageAppearance.current ?: resolved.global
    if (current === next) {
        content()
        return
    }
    val colors = remember(resolved.baseColors, next.accent) { resolved.baseColors.withAppearance(next.accent) }
    val scheme = remember(resolved.baseScheme, next.accent) { resolved.baseScheme.withAppearance(next.accent) }
    CompositionLocalProvider(LocalQhPageAppearance provides next, LocalQinghuiColors provides colors) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}

@Composable
internal fun QhAppearanceRoot(resolved: QhResolvedAppearance, content: @Composable () -> Unit) {
    CompositionLocalProvider(
        LocalQhResolvedAppearance provides resolved,
        LocalQhPageAppearance provides resolved.global,
        content = content,
    )
}

@Composable
@ReadOnlyComposable
internal fun qhMonthDatesStartAligned(): Boolean =
    (LocalQhPageAppearance.current ?: LocalQhResolvedAppearance.current?.global)?.explicitMonthAlignment == "left"

// Layout switches below use different thresholds: matrix sections stacks at fontScale 1.75,
// the other font-driven switches use QhControlPolicy.largeFontScale, and qhMenuUsesBottom is
// layout-only.
@Composable
internal fun qhMatrixUsesSections(): Boolean =
    qhLayout(QhLayout.Matrix) == "sections" || androidx.compose.ui.platform.LocalDensity.current.fontScale >= 1.75f

@Composable
internal fun qhYearColumns(): Int =
    if (qhLayout(QhLayout.Month) == "left" || androidx.compose.ui.platform.LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale) 2 else 3

@Composable
internal fun qhBoardUsesSections(): Boolean = qhLayout(QhLayout.Board) == "sections"

@Composable
internal fun qhQuickUsesWideAction(): Boolean =
    qhLayout(QhLayout.Quick) == "wide" || androidx.compose.ui.platform.LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale

@Composable
internal fun qhConfirmationUsesStack(): Boolean =
    qhLayout(QhLayout.Dialog) == "stack" || androidx.compose.ui.platform.LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale

@Composable
internal fun qhMenuUsesBottom(): Boolean = qhLayout(QhLayout.Menupos) == "bottom"

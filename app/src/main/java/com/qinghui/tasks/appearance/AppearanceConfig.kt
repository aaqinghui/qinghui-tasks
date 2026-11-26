package com.qinghui.tasks.appearance

import com.qinghui.tasks.ThemeMode
import com.qinghui.tasks.ThemePalette

internal enum class AppearanceRhythm(val id: String, val label: String) {
    Compact("compact", "紧凑"),
    Regular("regular", "标准"),
    Roomy("roomy", "宽松"),
}

internal data class AppearanceStyle(
    val radius: Int? = null,
    val rhythm: AppearanceRhythm? = null,
    val accent: String? = null,
) {
    fun overlay(override: AppearanceStyle?) = if (override == null) this else AppearanceStyle(
        radius = override.radius ?: radius,
        rhythm = override.rhythm ?: rhythm,
        accent = override.accent ?: accent,
    )
}

internal data class AppearanceLayer(
    val style: AppearanceStyle = AppearanceStyle(),
    val components: Map<String, AppearanceStyle> = emptyMap(),
    val layout: Map<String, String> = emptyMap(),
    val orders: Map<String, List<String>> = emptyMap(),
) {
    fun styleFor(role: String?) = if (role == null) style else components[role] ?: AppearanceStyle()

    fun editStyle(role: String?, edit: (AppearanceStyle) -> AppearanceStyle): AppearanceLayer {
        val next = edit(styleFor(role))
        return when {
            role == null -> copy(style = next)
            next == AppearanceStyle() -> copy(components = components - role)
            else -> copy(components = components + (role to next))
        }
    }
}

internal data class AppearanceConfig(
    val preset: String = "calm",
    val mode: ThemeMode? = null,
    val brand: ThemePalette? = null,
    val global: AppearanceLayer = AppearanceLayer(),
    val pages: Map<String, AppearanceLayer> = emptyMap(),
) {
    fun isBareCompactLayout() = preset == "compact" && global == AppearanceLayer() && pages.isEmpty()

    fun layer(page: String?) = if (page == null) global else pages[page] ?: AppearanceLayer()

    fun editLayer(page: String?, edit: (AppearanceLayer) -> AppearanceLayer): AppearanceConfig {
        val next = edit(layer(page))
        return when {
            page == null -> copy(global = next)
            next == AppearanceLayer() -> copy(pages = pages - page)
            else -> copy(pages = pages + (page to next))
        }
    }

    fun style(page: String?, role: String? = null): AppearanceStyle {
        val scoped = pages[page]
        return global.style.overlay(role?.let(global.components::get))
            .overlay(scoped?.style).overlay(role?.let { scoped?.components?.get(it) })
    }

    fun layout(catalog: AppearanceCatalog, page: String?): Map<String, String> =
        catalog.presets.getValue(preset) + global.layout + pages[page]?.layout.orEmpty()

    fun order(catalog: AppearanceCatalog, scene: String): List<String> =
        pages[catalog.scenes.getValue(scene).page]?.orders?.get(scene) ?: catalog.order(preset, scene)
}

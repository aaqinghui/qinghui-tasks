// Strict v2 appearance codec used as a portable profile format. read() rejects oversized text
// (64 KiB), unknown keys, duplicate JSON keys, invalid enums and incomplete scene orders before
// building a config; legacy ":root" v1 declarations are migrated to the same AppearanceConfig.
// write() emits only v2 keys and falls back to compact JSON when pretty text would exceed the
// cap. Errors are user-facing Chinese messages shown by the editor.
// Harmony mirror: theme/AppearanceRules.ets (same format and size limit).
package com.qinghui.tasks.appearance

import com.google.gson.GsonBuilder
import com.google.gson.JsonArray
import com.google.gson.JsonElement
import com.google.gson.JsonNull
import com.google.gson.JsonObject
import com.google.gson.JsonPrimitive
import com.google.gson.Strictness
import com.google.gson.stream.JsonReader
import com.google.gson.stream.JsonToken
import com.qinghui.tasks.ThemeMode
import com.qinghui.tasks.ThemePalette
import java.io.IOException
import java.io.StringReader
import java.util.Locale

internal const val AppearanceMaxBytes = 64 * 1024
private const val MaxJsonDepth = 12
private val HexColor = Regex("#[0-9a-fA-F]{6}")
private val LegacyVariable = Regex("""--qh-([a-z-]+)\s*:\s*(.+)""")
private val LegacyPixels = Regex("""([0-9]+)px""")
private val ExportJson = GsonBuilder().setPrettyPrinting().disableHtmlEscaping().create()
private val CompactJson = GsonBuilder().disableHtmlEscaping().create()

internal class AppearanceFormatException(message: String) : IllegalArgumentException(message)

internal fun normalizeAppearanceAccent(value: String): String {
    if (!HexColor.matches(value)) throw AppearanceFormatException("强调色须为六位色值，例如 #4D6EF5。")
    return value.uppercase(Locale.ROOT)
}

internal class AppearanceCodec(private val catalog: AppearanceCatalog) {
    // Validate the whole document before constructing a config; errors never partially apply.
    fun read(text: String): AppearanceConfig {
        if (text.length > AppearanceMaxBytes || text.toByteArray(Charsets.UTF_8).size > AppearanceMaxBytes) {
            throw AppearanceFormatException("主题文本超过 64 KiB。")
        }
        val trimmed = text.removePrefix("\uFEFF").trim()
        if (trimmed.startsWith(":root")) return readLegacy(trimmed)
        val root = readStrictJson(trimmed).objectWithKeys(
            setOf("version", "preset", "brand", "mode", "style", "components", "layout", "pages"),
            "主题",
        )
        if (root["version"]?.intIn(2..2) != 2) invalid("主题版本须为 2。")
        val preset = root["preset"]?.choice(catalog.presets.keys, "预设") ?: catalog.defaultPreset
        val pageRules = root["pages"]?.objectWithKeys(catalog.pages.keys, "页面")
        return AppearanceConfig(
            preset = preset,
            mode = root["mode"]?.choice(modes.keys, "显示模式")?.let(modes::getValue),
            brand = root["brand"]?.choice(brands.keys, "品牌")?.let(brands::getValue),
            global = readLayer(root),
            pages = pageRules?.asMap()?.mapValues { (page, value) ->
                val rules = value.objectWithKeys(setOf("style", "components", "layout", "orders"), "页面规则")
                readLayer(rules).copy(orders = readOrders(page, rules["orders"]))
            }.orEmpty(),
        )
    }

    fun write(config: AppearanceConfig): String {
        val root = JsonObject().apply {
            addProperty("version", 2)
            addProperty("preset", config.preset)
            config.mode?.let { addProperty("mode", it.name.lowercase(Locale.ROOT)) }
            config.brand?.let { addProperty("brand", it.name.lowercase(Locale.ROOT)) }
            writeLayer(config.global)
            if (config.pages.isNotEmpty()) {
                add("pages", JsonObject().apply {
                    config.pages.forEach { (page, layer) -> add(page, JsonObject().apply { writeLayer(layer) }) }
                })
            }
        }
        // Prefer pretty JSON but never exceed the import cap; compact is still v2.
        val pretty = ExportJson.toJson(root)
        return if (pretty.toByteArray(Charsets.UTF_8).size <= AppearanceMaxBytes) pretty else CompactJson.toJson(root)
    }

    private fun readLayer(objectValue: JsonObject) = AppearanceLayer(
        style = objectValue["style"]?.let(::readStyle) ?: AppearanceStyle(),
        components = objectValue["components"]?.objectWithKeys(catalog.roles.keys, "控件类型")
            ?.asMap()?.mapValues { (_, value) -> readStyle(value) }.orEmpty(),
        layout = objectValue["layout"]?.objectWithKeys(catalog.layouts.keys, "页面排布")?.asMap()
            ?.mapValues { (key, value) -> value.choice(catalog.layouts.getValue(key).choices.keys, "排布 $key") }.orEmpty(),
    )

    private fun readStyle(value: JsonElement): AppearanceStyle {
        val style = value.objectWithKeys(setOf("radius", "rhythm", "accent"), "控件样式")
        return AppearanceStyle(
            radius = style["radius"]?.let { it.intIn(0..32) ?: invalid("圆角须为 0 至 32 的整数。") },
            rhythm = style["rhythm"]?.choice(rhythms.keys, "间距")?.let(rhythms::getValue),
            accent = style["accent"]?.let { normalizeAppearanceAccent(it.stringValue("强调色")) },
        )
    }

    private fun readOrders(page: String, value: JsonElement?): Map<String, List<String>> {
        if (value == null) return emptyMap()
        val available = catalog.scenes.filterValues { it.page == page }
        return value.objectWithKeys(available.keys, "页面区块").asMap().mapValues { (scene, order) ->
            val slots = available.getValue(scene).slots.keys
            if (!order.isJsonArray || order.asJsonArray.size() != slots.size) invalidOrder()
            order.asJsonArray.map { it.stringValue("区块") }.also {
                if (it.toSet() != slots) invalidOrder()
            }
        }
    }

    // v1 ":root" variables map onto the same fields; unknown or duplicate variables are rejected.
    private fun readLegacy(text: String): AppearanceConfig {
        val opening = text.indexOf('{')
        if (opening < 0 || text.substring(0, opening).trimEnd() != ":root" || text.last() != '}') {
            invalid("请填写 v2 JSON 或 v1 的 :root 变量。")
        }
        val declarations = text.substring(opening + 1, text.lastIndex)
        if (declarations.any { it == '{' || it == '}' }) invalid("v1 样式项无效。")
        var layer = AppearanceLayer()
        val seen = mutableSetOf<String>()
        for (declaration in declarations.split(';').map(String::trim).filter(String::isNotEmpty)) {
            val (key, value) = LegacyVariable.matchEntire(declaration)?.destructured
                ?: invalid("v1 样式项无效。")
            if (!seen.add(key)) invalid("v1 样式项重复。")
            layer = when (key) {
                "accent" -> layer.editStyle(null) { it.copy(accent = normalizeAppearanceAccent(value)) }
                "row-density" -> {
                    val rhythm = when (value) {
                        "comfortable" -> AppearanceRhythm.Regular
                        "compact" -> AppearanceRhythm.Compact
                        else -> invalid("v1 行密度无效。")
                    }
                    layer.editStyle(null) { it.copy(rhythm = rhythm) }
                }
                "list-divider" -> {
                    if (value !in catalog.layouts.getValue("divider").choices) invalid("v1 行分隔无效。")
                    layer.copy(layout = layer.layout + ("divider" to value))
                }
                "card-radius", "button-radius", "sheet-radius" -> {
                    val radius = LegacyPixels.matchEntire(value)?.groupValues?.get(1)?.toIntOrNull()
                    if (radius == null || radius !in 0..32) invalid("v1 圆角须为 0 至 32px。")
                    layer.editStyle(key.substringBefore('-')) { it.copy(radius = radius) }
                }
                else -> invalid("存在未登记的 v1 样式。")
            }
        }
        return AppearanceConfig(preset = catalog.defaultPreset, global = layer)
    }

    private fun JsonObject.writeLayer(layer: AppearanceLayer) {
        if (layer.style != AppearanceStyle()) add("style", layer.style.toJson())
        if (layer.components.isNotEmpty()) add("components", JsonObject().apply {
            layer.components.forEach { (role, style) -> add(role, style.toJson()) }
        })
        if (layer.layout.isNotEmpty()) add("layout", JsonObject().apply {
            layer.layout.forEach { (key, value) -> addProperty(key, value) }
        })
        if (layer.orders.isNotEmpty()) add("orders", JsonObject().apply {
            layer.orders.forEach { (scene, order) -> add(scene, JsonArray().apply { order.forEach(::add) }) }
        })
    }

    private fun AppearanceStyle.toJson() = JsonObject().apply {
        radius?.let { addProperty("radius", it) }
        rhythm?.let { addProperty("rhythm", it.id) }
        accent?.let { addProperty("accent", it) }
    }

    private companion object {
        val modes = ThemeMode.entries.associateBy { it.name.lowercase(Locale.ROOT) }
        val brands = ThemePalette.entries.associateBy { it.name.lowercase(Locale.ROOT) }
        val rhythms = AppearanceRhythm.entries.associateBy { it.id }
    }
}

private fun readStrictJson(text: String): JsonElement = try {
    JsonReader(StringReader(text)).use { reader ->
        reader.strictness = Strictness.STRICT
        val value = reader.readElement(0)
        if (reader.peek() != JsonToken.END_DOCUMENT) invalid("主题文本只能包含一份规则。")
        value
    }
} catch (_: IOException) {
    invalid("JSON 格式有误，请检查引号、括号和逗号。")
} catch (_: IllegalStateException) {
    invalid("JSON 格式有误，请检查引号、括号和逗号。")
} catch (_: NumberFormatException) {
    invalid("主题的数字格式无效。")
}

private fun JsonReader.readElement(depth: Int): JsonElement {
    if (depth > MaxJsonDepth) invalid("主题规则嵌套过深。")
    return when (peek()) {
        JsonToken.BEGIN_OBJECT -> JsonObject().also { result ->
            beginObject()
            while (hasNext()) {
                val key = nextName()
                if (result.has(key)) invalid("主题规则包含重复键。")
                result.add(key, readElement(depth + 1))
            }
            endObject()
        }
        JsonToken.BEGIN_ARRAY -> JsonArray().also { result ->
            beginArray()
            while (hasNext()) result.add(readElement(depth + 1))
            endArray()
        }
        JsonToken.STRING -> JsonPrimitive(nextString())
        JsonToken.NUMBER -> JsonPrimitive(nextString().toBigDecimal())
        JsonToken.BOOLEAN -> JsonPrimitive(nextBoolean())
        JsonToken.NULL -> {
            nextNull()
            JsonNull.INSTANCE
        }
        else -> invalid("缺少有效的 JSON 值。")
    }
}

private fun JsonElement.objectWithKeys(keys: Set<String>, label: String): JsonObject {
    if (!isJsonObject) invalid("${label}须为对象。")
    return asJsonObject.also { if (!keys.containsAll(it.keySet())) invalid("${label}包含未登记的键。") }
}

private fun JsonElement.stringValue(label: String): String =
    if (isJsonPrimitive && asJsonPrimitive.isString) asString else invalid("${label}须为文本。")

private fun JsonElement.choice(allowed: Set<String>, label: String): String =
    stringValue(label).also { if (it !in allowed) invalid("${label}的值无效。") }

private fun JsonElement.intIn(range: IntRange): Int? {
    if (!isJsonPrimitive || !asJsonPrimitive.isNumber) return null
    val number = asBigDecimal
    if (number < range.first.toBigDecimal() || number > range.last.toBigDecimal()) return null
    return if (number.stripTrailingZeros().scale() <= 0) number.toInt() else null
}

private fun invalidOrder(): Nothing = invalid("区块顺序须包含该场景的每个区块一次。")
private fun invalid(message: String): Nothing = throw AppearanceFormatException(message)

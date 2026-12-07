package com.qinghui.tasks.appearance

import com.google.gson.JsonParser
import com.qinghui.tasks.ThemeMode
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class AppearanceCodecTest {
    private val catalogJson = File(requireNotNull(System.getProperty("qinghui.appearance.catalog"))).readText()
    private val tokenJson = File(requireNotNull(System.getProperty("qinghui.appearance.tokens"))).readText()
    private val catalog = AppearanceCatalog.fromJson(catalogJson, tokenJson)
    private val codec = AppearanceCodec(catalog)
    private val cases = JsonParser.parseString(File(requireNotNull(System.getProperty("qinghui.appearance.cases"))).readText()).asJsonObject

    @Test
    fun sharedResolutionCasesAndRoundTrip() {
        val themes = cases.getAsJsonObject("themes").asMap().mapValues { codec.read(it.value.toString()) }
        themes.values.forEach { assertEquals(it, codec.read(codec.write(it))) }
        assertEquals(ThemeMode.System, themes.getValue("mixed").mode)

        for (entry in cases.getAsJsonArray("resolve")) {
            val item = entry.asJsonObject
            val config = themes.getValue(item["theme"].asString)
            val scene = item["scene"].asString
            val page = catalog.scenes.getValue(scene).page
            val style = config.style(page, item["role"]?.asString)
            val styleFields = mapOf("radius" to style.radius, "rhythm" to style.rhythm?.id, "accent" to style.accent)
            item.getAsJsonObject("style")?.asMap()?.forEach { (attribute, expected) ->
                assertEquals("$scene/$attribute", expected.asString, styleFields[attribute].toString())
            }
            item.getAsJsonObject("layout")?.asMap()?.forEach { (key, expected) ->
                assertEquals("$scene/$key", expected.asString, config.layout(catalog, page)[key])
            }
            item.getAsJsonArray("order")?.let { expected ->
                assertEquals(scene, expected.map { it.asString }, config.order(catalog, scene))
            }
        }
    }

    @Test
    fun invalidSharedRulesCannotReplaceDraft() {
        val active = codec.read(cases.getAsJsonObject("themes")["mixed"].toString())
        for (value in cases.getAsJsonArray("rejectAndKeepActive")) {
            assertThrows(AppearanceFormatException::class.java) { codec.read(value.toString()) }
            assertEquals("compact", active.preset)
            assertEquals("bottom", active.layout(catalog, "editor")["actions"])
        }
    }

    @Test
    fun sharedV1MapsToV2Rules() {
        val legacy = cases.getAsJsonObject("legacy")
        val actual = codec.read(legacy["input"].asString)
        val encoded = JsonParser.parseString(codec.write(actual)).asJsonObject
        legacy.getAsJsonObject("expected").asMap().forEach { (key, value) -> assertEquals(value, encoded[key]) }
        assertEquals(actual, codec.read(encoded.toString()))
    }

    @Test
    fun rejectsMalformedDuplicateUnknownWrongTypeAndOversizeText() {
        listOf(
            """{"version":2,}""",
            """{'version':2}""",
            """{/* Comment */"version":2}""",
            """{"version":2,"version":2}""",
            """{"version":2,"style":{"radius":1,"radius":2}}""",
            """{"version":2,"brand":null}""",
            """{"version":"2"}""",
            """{"version":2,"style":{"radius":8.1}}""",
            """{"version":2,"style":{"radius":1e2000000000}}""",
            """{"version":2,"layout":{"quick":true}}""",
            """{"version":2,"components":{"notRegistered":{}}}""",
            """{"version":2,"pages":{"editor":{"orders":{"editor":["checklist","schedule"]}}}}""",
            """{"version":2}{"version":2}""",
            """<script>window.alert(1)</script>""",
            """:root { --qh-accent: url(abc); }""",
            """:root { --qh-card-radius: 1px; --qh-card-radius: 4px; }""",
            """{"version":2}""" + " ".repeat(AppearanceMaxBytes),
            "中".repeat(AppearanceMaxBytes / 3 + 1),
        ).forEach { text -> assertThrows(AppearanceFormatException::class.java) { codec.read(text) } }
    }

    @Test
    fun defaultsExampleAndCatalogMatchSharedSource() {
        assertEquals(QhRole.entries.map { it.id }.toSet(), catalog.roles.keys)
        assertEquals(QhLayout.entries.map { it.id }.toSet(), catalog.layouts.keys)
        assertEquals(39, catalog.scenes.size)
        assertEquals(25, catalog.pages.size)
        val defaults = codec.read("""{"version":2}""")
        assertEquals(catalog.defaultPreset, defaults.preset)
        QhLayout.entries.forEach { assertEquals(it.default, defaults.layout(catalog, null).getValue(it.id)) }
        val example = JsonParser.parseString(catalogJson).asJsonObject["example"]
        assertEquals(20, codec.read(example.toString()).style("editor", "button").radius)
        assertTrue(catalog.scenes.values.all { it.page in catalog.pages })
    }

    @Test
    fun sharedAppearanceTokensApplyPresetAndExplicitGeometry() {
        assertEquals(catalog.roles.keys, catalog.tokens.roleRadius.keys)
        assertEquals(12, catalog.tokens.radius("button", "calm"))
        assertEquals(8, catalog.tokens.radius("button", "compact"))
        assertEquals(20, catalog.tokens.radius("button", "calm", explicit = 20))
        assertEquals(20, catalog.tokens.radius("button", "compact", explicit = 20))
        assertEquals(6, catalog.tokens.gap("compact"))
        assertEquals(10, catalog.tokens.gap("calm"))
        assertEquals(14, catalog.tokens.gap("compact", AppearanceRhythm.Roomy))
    }

    @Test
    fun layoutOnlyExportKeepsModeAndBrandOptional() {
        val config = codec.read("""{"version":2,"preset":"compact"}""")
        assertEquals(null, config.mode)
        assertEquals(null, config.brand)
        val written = JsonParser.parseString(codec.write(config)).asJsonObject
        assertEquals(setOf("version", "preset"), written.keySet())
        assertEquals(config, codec.read(written.toString()))
    }

    @Test
    fun resetSinglePropertyAndPresetPreserveOtherOverrides() {
        val config = codec.read(cases.getAsJsonObject("themes")["mixed"].toString())
        val inherited = config.editLayer("editor") { layer -> layer.editStyle("button") { it.copy(radius = null) } }
        assertEquals(12, inherited.style("editor", "button").radius)
        assertEquals(AppearanceRhythm.Regular, inherited.style("editor", "button").rhythm)
        val changedPreset = inherited.copy(preset = "calm")
        assertEquals("bottom", changedPreset.layout(catalog, "editor")["actions"])
        assertEquals(listOf("tags", "schedule", "checklist"), changedPreset.order(catalog, "editor"))
    }
}

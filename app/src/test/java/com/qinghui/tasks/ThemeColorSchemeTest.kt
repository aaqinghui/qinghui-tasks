package com.qinghui.tasks

import androidx.compose.ui.graphics.Color
import org.junit.Assert.assertEquals
import org.junit.Test

class ThemeColorSchemeTest {
    @Test
    fun `all palettes use the same neutral roles in light mode`() {
        assertNeutralRoles(false, Color(0xFFF7F8FB), Color.White, Color(0xFFE8EBF2))
    }

    @Test
    fun `all palettes use the same neutral roles in dark mode`() {
        assertNeutralRoles(true, Color(0xFF0E1118), Color(0xFF171B24), Color(0xFF2A3040))
    }

    private fun assertNeutralRoles(dark: Boolean, canvas: Color, surface: Color, line: Color) {
        val schemes = ThemePalette.entries.map { themeColorScheme(it, dark) }
        val baseline = schemes.first()
        assertEquals(schemes.size, schemes.map { it.primary }.distinct().size)
        assertEquals(schemes.size, schemes.map { it.primaryContainer }.distinct().size)
        schemes.forEach { scheme ->
            assertEquals(canvas, scheme.background)
            assertEquals(surface, scheme.surface)
            assertEquals(line, scheme.outline)
            assertEquals(line, scheme.outlineVariant)
            assertEquals(baseline.surfaceVariant, scheme.surfaceVariant)
            assertEquals(baseline.surfaceContainerLowest, scheme.surfaceContainerLowest)
            assertEquals(baseline.surfaceContainerLow, scheme.surfaceContainerLow)
            assertEquals(baseline.surfaceContainer, scheme.surfaceContainer)
            assertEquals(baseline.surfaceContainerHigh, scheme.surfaceContainerHigh)
            assertEquals(baseline.surfaceContainerHighest, scheme.surfaceContainerHighest)
        }
    }
}

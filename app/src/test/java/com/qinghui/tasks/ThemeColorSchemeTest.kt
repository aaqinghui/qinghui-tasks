package com.qinghui.tasks

import org.junit.Assert.assertNotEquals
import org.junit.Test

class ThemeColorSchemeTest {
    @Test
    fun `neutral containers follow every brand palette in light mode`() {
        val schemes = ThemePalette.entries.map { themeColorScheme(it, dark = false) }

        assertNotEquals(schemes[0].surfaceVariant, schemes[1].surfaceVariant)
        assertNotEquals(schemes[0].surfaceVariant, schemes[2].surfaceVariant)
        assertNotEquals(schemes[0].surfaceVariant, schemes[3].surfaceVariant)
        assertNotEquals(schemes[0].surfaceContainerHigh, schemes[1].surfaceContainerHigh)
        assertNotEquals(schemes[0].outlineVariant, schemes[2].outlineVariant)
    }

    @Test
    fun `neutral containers follow every brand palette in dark mode`() {
        val schemes = ThemePalette.entries.map { themeColorScheme(it, dark = true) }

        assertNotEquals(schemes[0].background, schemes[1].background)
        assertNotEquals(schemes[0].surfaceVariant, schemes[2].surfaceVariant)
        assertNotEquals(schemes[0].surfaceContainerHighest, schemes[3].surfaceContainerHighest)
    }
}

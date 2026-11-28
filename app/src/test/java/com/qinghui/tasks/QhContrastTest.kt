package com.qinghui.tasks

import androidx.compose.ui.graphics.Color
import com.qinghui.tasks.design.QhMinOutlineContrast
import com.qinghui.tasks.design.QhMinTextContrast
import com.qinghui.tasks.design.qhContrastRatio
import com.qinghui.tasks.design.qhSwitchOnTrack
import com.qinghui.tasks.design.qhOutlineColor
import com.qinghui.tasks.design.qhReadableColor
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class QhContrastTest {
    private val blue = Color(0xFF4D6EF5)
    private val blueSoftLight = Color(0xFFEDF1FF)
    private val blueSoftDark = Color(0xFF232C4C)
    private val inkDark = Color(0xFFE7EBF5)
    private val inkLight = Color(0xFF182033)
    private val surfaceLight = Color(0xFFFFFFFF)
    private val surfaceDark = Color(0xFF171B24)
    private val highRedDark = Color(0xFFFF8F8C)
    private val mutedStrongDark = Color(0xFFBCC5D5)

    @Test
    fun switchWhiteThumbRemainsVisibleOnBrandAndCustomTracks() {
        for (dark in listOf(false, true)) {
            for (brand in ThemePalette.entries) {
                val scheme = themeColorScheme(brand, dark)
                for (accent in listOf(scheme.primary, Color.White, Color.Yellow.copy(alpha = 0.35f))) {
                    val track = qhSwitchOnTrack(accent, scheme.surface)
                    assertTrue(qhContrastRatio(Color.White, track) >= QhMinOutlineContrast)
                }
            }
        }
        assertEquals(blue, qhSwitchOnTrack(blue, surfaceLight))
    }

    @Test
    fun secondaryButtonUsesReadableInkInBothThemes() {
        assertTrue(qhContrastRatio(inkLight, blueSoftLight) >= QhMinTextContrast)
        assertTrue(qhContrastRatio(inkDark, blueSoftDark) >= QhMinTextContrast)
    }

    @Test
    fun textButtonFallsBackToReadableInkOnLightSurface() {
        val foreground = qhReadableColor(blue, surfaceLight, inkLight)

        assertEquals(inkLight, foreground)
        assertTrue(qhContrastRatio(foreground, surfaceLight) >= QhMinTextContrast)
    }

    @Test
    fun textButtonFallsBackToReadableInkOnDarkSurface() {
        val foreground = qhReadableColor(blue, surfaceDark, inkDark)

        assertEquals(inkDark, foreground)
        assertTrue(qhContrastRatio(foreground, surfaceDark) >= QhMinTextContrast)
    }

    @Test
    fun snackbarActionContrastPassesOnInkContainer() {
        val action = Color(0xFFEDF1FF)

        assertTrue(qhContrastRatio(action, inkLight) >= QhMinTextContrast)
        assertTrue(qhContrastRatio(blueSoftDark, inkDark) >= QhMinTextContrast)
    }

    @Test
    fun chipAndSnackbarDarkForegroundsMeetContrast() {
        val selectedChip = qhReadableColor(blue, blueSoftDark, inkDark)
        assertTrue(qhContrastRatio(selectedChip, blueSoftDark) >= QhMinTextContrast)
        assertTrue(qhContrastRatio(highRedDark, surfaceDark) >= QhMinTextContrast)
        assertTrue(qhContrastRatio(mutedStrongDark, surfaceDark) >= QhMinTextContrast)
    }

    @Test
    fun interactiveOutlinesContrastWithTheFillAndTheAdjacentSurface() {
        listOf(false, true).forEach { dark ->
            ThemePalette.entries.forEach { palette ->
                val scheme = themeColorScheme(palette, dark)
                val muted = if (dark) Color(0xFF929CB1) else Color(0xFF8B93A7)
                val candidates = listOf(
                    Triple(scheme.surface, scheme.background, muted),
                    Triple(scheme.primaryContainer, scheme.background, scheme.primary),
                    Triple(scheme.primaryContainer, scheme.surface, scheme.primary),
                    Triple(scheme.surface, scheme.errorContainer, muted),
                    Triple(scheme.surface, scheme.primaryContainer, muted),
                    Triple(scheme.surface, scheme.tertiaryContainer, muted),
                    Triple(scheme.surface, scheme.secondaryContainer, muted),
                )
                candidates.forEach { (fill, adjacent, preferred) ->
                    val outline = qhOutlineColor(preferred, fill, adjacent, scheme.onSurfaceVariant, scheme.onSurface)
                    assertTrue("$palette dark=$dark outline against fill", qhContrastRatio(outline, fill) >= QhMinOutlineContrast)
                    assertTrue("$palette dark=$dark outline against adjacent", qhContrastRatio(outline, adjacent) >= QhMinOutlineContrast)
                }
            }
        }
    }

    @Test
    fun outlineChecksCompositedColorForTranslucentAccents() {
        val mutedLight = Color(0xFF6F778A)
        val outline = qhOutlineColor(
            preferred = Color.Black.copy(alpha = 0.12f),
            fill = surfaceLight,
            adjacent = blueSoftLight,
            muted = mutedLight,
            ink = inkLight,
        )

        assertEquals(mutedLight, outline)
    }
}

package com.qinghui.tasks

import androidx.compose.ui.graphics.Color
import com.qinghui.tasks.design.QhMinTextContrast
import com.qinghui.tasks.design.qhContrastRatio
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
}

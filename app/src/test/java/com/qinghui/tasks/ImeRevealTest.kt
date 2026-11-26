package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Test

class ImeRevealTest {
    @Test fun expansionStartsWithTheActualKeyboardAndExcludesTheNavigationBar() {
        assertEquals(0f, imeRevealFraction(24, 0, 24), 0f)
        assertEquals(0f, imeRevealFraction(24, 324, 24), 0f)
        assertEquals(0.5f, imeRevealFraction(174, 324, 24), 0f)
        assertEquals(1f, imeRevealFraction(324, 324, 24), 0f)
        assertEquals(1f, imeRevealFraction(330, 324, 24), 0f)
    }
}

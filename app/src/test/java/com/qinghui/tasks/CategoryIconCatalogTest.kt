package com.qinghui.tasks

import com.qinghui.tasks.data.TaskCategory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CategoryIconCatalogTest {
    @Test
    fun catalogIsLargeUniqueAndCoversDefaultCategories() {
        val all = CategoryIconCatalog.all

        assertTrue("expected a useful built-in catalog", all.size >= 40)
        assertEquals(all.size, all.map { it.symbol }.distinct().size)
        assertTrue(all.all { it.symbol.isNotBlank() && it.name.isNotBlank() })

        TaskCategory.defaultCategories.forEach { category ->
            assertTrue(
                "default category icon ${category.icon} is missing from the picker",
                all.any { it.symbol == category.icon },
            )
        }
    }
}

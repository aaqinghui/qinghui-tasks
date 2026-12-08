package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Test

class QhMarkdownTest {
    @Test
    fun plainTextFlattensBlocks() {
        val blocks = listOf(
            MarkdownBlock(
                kind = "heading",
                level = 2,
                inlines = listOf(MarkdownInline("text", text = "标题")),
            ),
            MarkdownBlock(
                kind = "paragraph",
                inlines = listOf(
                    MarkdownInline("text", text = "普通"),
                    MarkdownInline(
                        kind = "strong",
                        inlines = listOf(MarkdownInline("text", text = "粗体")),
                    ),
                    MarkdownInline(
                        kind = "link",
                        href = "https://example.com",
                        inlines = listOf(MarkdownInline("text", text = "链接")),
                    ),
                    MarkdownInline("break"),
                ),
            ),
            MarkdownBlock(
                kind = "list",
                items = listOf(
                    MarkdownListItem(
                        blocks = listOf(
                            MarkdownBlock(
                                kind = "paragraph",
                                inlines = listOf(MarkdownInline("text", text = "项目")),
                            ),
                        ),
                    ),
                    MarkdownListItem(
                        blocks = listOf(
                            MarkdownBlock(
                                kind = "paragraph",
                                inlines = listOf(MarkdownInline("text", text = "完成")),
                            ),
                        ),
                        checked = true,
                    ),
                ),
            ),
            MarkdownBlock(
                kind = "list",
                ordered = true,
                start = 3,
                items = listOf(
                    MarkdownListItem(
                        blocks = listOf(
                            MarkdownBlock(
                                kind = "paragraph",
                                inlines = listOf(MarkdownInline("text", text = "第一")),
                            ),
                        ),
                    ),
                    MarkdownListItem(
                        blocks = listOf(
                            MarkdownBlock(
                                kind = "paragraph",
                                inlines = listOf(MarkdownInline("text", text = "第二")),
                            ),
                        ),
                    ),
                ),
            ),
            MarkdownBlock(
                kind = "quote",
                blocks = listOf(
                    MarkdownBlock(
                        kind = "paragraph",
                        inlines = listOf(MarkdownInline("text", text = "引用")),
                    ),
                ),
            ),
            MarkdownBlock(kind = "code", lang = "kotlin", text = "val x = 1"),
            MarkdownBlock(
                kind = "table",
                header = listOf(
                    listOf(MarkdownInline("text", text = "时间")),
                    listOf(MarkdownInline("text", text = "安排")),
                ),
                rows = listOf(
                    listOf(
                        listOf(MarkdownInline("text", text = "09:00")),
                        listOf(MarkdownInline("text", text = "回学校")),
                    ),
                ),
            ),
            MarkdownBlock(kind = "hr"),
        )

        assertEquals(
            "标题\n" +
                "普通粗体链接\n\n" +
                "• 项目\n" +
                "☑ 完成\n" +
                "3. 第一\n" +
                "4. 第二\n" +
                "引用\n" +
                "val x = 1\n" +
                "时间 | 安排 | \n" +
                "09:00 | 回学校 |",
            markdownPlainText(blocks),
        )
    }

    @Test
    fun plainTextKeepsCodeAndSoftBreaks() {
        val blocks = listOf(
            MarkdownBlock(
                kind = "paragraph",
                inlines = listOf(
                    MarkdownInline("text", text = "前"),
                    MarkdownInline("code", text = "code"),
                    MarkdownInline("break"),
                    MarkdownInline("text", text = "后"),
                ),
            ),
            MarkdownBlock(kind = "code", text = "a\nb"),
        )

        assertEquals("前code\n后\na\nb", markdownPlainText(blocks))
    }
}

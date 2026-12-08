package com.qinghui.tasks

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.LinkInteractionListener
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import org.json.JSONArray
import org.json.JSONObject

private val MarkdownQuoteBarWidth = 3.dp
private val MarkdownRuleHeight = 1.dp
private val MarkdownTableCellWidth = 120.dp
private val MarkdownListMarkerMinWidth = 18.dp

internal data class MarkdownInline(
    val kind: String,
    val text: String = "",
    val href: String = "",
    val inlines: List<MarkdownInline> = emptyList(),
)

internal data class MarkdownListItem(
    val blocks: List<MarkdownBlock>,
    val checked: Boolean? = null,
)

internal data class MarkdownBlock(
    val kind: String,
    val level: Int = 0,
    val inlines: List<MarkdownInline> = emptyList(),
    val text: String = "",
    val lang: String = "",
    val ordered: Boolean = false,
    val start: Int = 1,
    val items: List<MarkdownListItem> = emptyList(),
    val blocks: List<MarkdownBlock> = emptyList(),
    val align: List<String> = emptyList(),
    val header: List<List<MarkdownInline>> = emptyList(),
    val rows: List<List<List<MarkdownInline>>> = emptyList(),
)

internal fun parseMarkdownBlocks(array: JSONArray?): List<MarkdownBlock> {
    if (array == null) return emptyList()
    return buildList {
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            add(parseMarkdownBlock(item))
        }
    }
}

private fun parseMarkdownBlock(item: JSONObject): MarkdownBlock {
    val kind = item.optString("kind")
    return when (kind) {
        "heading" -> MarkdownBlock(
            kind = kind,
            level = item.optInt("level", 1),
            inlines = parseMarkdownInlines(item.optJSONArray("inlines")),
        )
        "paragraph" -> MarkdownBlock(
            kind = kind,
            inlines = parseMarkdownInlines(item.optJSONArray("inlines")),
        )
        "list" -> MarkdownBlock(
            kind = kind,
            ordered = item.optBoolean("ordered"),
            start = item.optInt("start", 1),
            items = parseListItems(item.optJSONArray("items")),
        )
        "quote" -> MarkdownBlock(
            kind = kind,
            blocks = parseMarkdownBlocks(item.optJSONArray("blocks")),
        )
        "code" -> MarkdownBlock(
            kind = kind,
            lang = item.optString("lang"),
            text = item.optString("text"),
        )
        "table" -> MarkdownBlock(
            kind = kind,
            align = parseStringList(item.optJSONArray("align")),
            header = parseCells(item.optJSONArray("header")),
            rows = buildList {
                val rows = item.optJSONArray("rows") ?: JSONArray()
                for (index in 0 until rows.length()) {
                    add(parseCells(rows.optJSONArray(index)))
                }
            },
        )
        else -> MarkdownBlock(kind = kind)
    }
}

private fun parseListItems(array: JSONArray?): List<MarkdownListItem> {
    if (array == null) return emptyList()
    return buildList {
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val task = item.optJSONObject("task")
            add(
                MarkdownListItem(
                    blocks = parseMarkdownBlocks(item.optJSONArray("blocks")),
                    checked = if (task == null) null else task.optBoolean("checked"),
                ),
            )
        }
    }
}

private fun parseCells(array: JSONArray?): List<List<MarkdownInline>> {
    if (array == null) return emptyList()
    return buildList {
        for (index in 0 until array.length()) {
            add(parseMarkdownInlines(array.optJSONArray(index)))
        }
    }
}

private fun parseStringList(array: JSONArray?): List<String> {
    if (array == null) return emptyList()
    return buildList {
        for (index in 0 until array.length()) {
            add(array.optString(index))
        }
    }
}

private fun parseMarkdownInlines(array: JSONArray?): List<MarkdownInline> {
    if (array == null) return emptyList()
    return buildList {
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val kind = item.optString("kind")
            add(
                MarkdownInline(
                    kind = kind,
                    text = item.optString("text"),
                    href = item.optString("href"),
                    inlines = parseMarkdownInlines(item.optJSONArray("inlines")),
                ),
            )
        }
    }
}

internal fun openExternalLink(context: Context, url: String) {
    val scheme = runCatching { Uri.parse(url).scheme?.lowercase() }.getOrNull()
    if (scheme != "http" && scheme != "https" && scheme != "mailto") {
        return
    }
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
}

@Composable
internal fun QhMarkdownMessage(
    blocks: List<MarkdownBlock>,
    fallback: String,
    rawText: String,
    showActions: Boolean = true,
    truncated: Boolean = false,
    modifier: Modifier = Modifier,
    onOpenLink: (String) -> Unit,
) {
    if (blocks.isEmpty()) {
        Text(
            fallback,
            style = MaterialTheme.typography.bodyLarge,
            color = Ink,
            modifier = modifier,
        )
        return
    }
    SelectionContainer {
        Column(
            modifier = modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        ) {
            blocks.forEach { block ->
                QhMarkdownBlockView(block, onOpenLink)
            }
            if (truncated) {
                Text(
                    "内容过长，仅显示前一部分",
                    style = MaterialTheme.typography.labelSmall,
                    color = Muted,
                )
            }
            if (showActions) {
                val clipboard = LocalClipboardManager.current
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                ) {
                    QhTextButton(onClick = {
                        clipboard.setText(AnnotatedString(markdownPlainText(blocks)))
                    }) { Text("复制") }
                    QhTextButton(onClick = {
                        clipboard.setText(AnnotatedString(rawText))
                    }) { Text("复制 Markdown") }
                }
            }
        }
    }
}

internal fun markdownPlainText(blocks: List<MarkdownBlock>): String {
    val builder = StringBuilder()
    fun appendInline(inlines: List<MarkdownInline>) {
        inlines.forEach { inline ->
            when (inline.kind) {
                "text", "code" -> builder.append(inline.text)
                "break" -> builder.append('\n')
                else -> appendInline(inline.inlines)
            }
        }
    }
    fun appendBlocks(items: List<MarkdownBlock>) {
        items.forEach { block ->
            when (block.kind) {
                "heading", "paragraph" -> {
                    appendInline(block.inlines)
                    builder.append('\n')
                }
                "list" -> block.items.forEachIndexed { index, item ->
                    builder.append(
                        when {
                            item.checked != null -> if (item.checked) "☑ " else "☐ "
                            block.ordered -> "${block.start + index}. "
                            else -> "• "
                        },
                    )
                    appendBlocks(item.blocks)
                }
                "quote", "block" -> appendBlocks(block.blocks)
                "code" -> {
                    builder.append(block.text).append('\n')
                }
                "table" -> {
                    block.header.forEach { cell ->
                        appendInline(cell)
                        builder.append(" | ")
                    }
                    if (block.header.isNotEmpty()) builder.append('\n')
                    block.rows.forEach { row ->
                        row.forEach { cell -> appendInline(cell); builder.append(" | ") }
                        builder.append('\n')
                    }
                }
                "hr" -> builder.append('\n')
            }
        }
    }
    appendBlocks(blocks)
    return builder.toString().trim()
}

@Composable
private fun QhMarkdownBlockView(block: MarkdownBlock, onOpenLink: (String) -> Unit) {
    when (block.kind) {
        "heading" -> Text(
            text = markdownText(block.inlines, onOpenLink),
            style = when (block.level) {
                1 -> MaterialTheme.typography.headlineSmall
                2 -> MaterialTheme.typography.titleLarge
                3 -> MaterialTheme.typography.titleMedium
                else -> MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Bold)
            },
            color = Ink,
        )
        "paragraph" -> Text(
            text = markdownText(block.inlines, onOpenLink),
            style = MaterialTheme.typography.bodyLarge,
            color = Ink,
        )
        "list" -> QhMarkdownList(block, onOpenLink)
        "quote" -> Row(
            modifier = Modifier.height(IntrinsicSize.Min).fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            Box(Modifier.width(MarkdownQuoteBarWidth).fillMaxHeight().background(Line))
            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                block.blocks.forEach { child -> QhMarkdownBlockView(child, onOpenLink) }
            }
        }
        "code" -> QhMarkdownCodeBlock(block)
        "table" -> QhMarkdownTable(block, onOpenLink)
        "hr" -> Box(
            Modifier.fillMaxWidth().height(MarkdownRuleHeight).background(Line),
        )
        else -> Unit
    }
}

@Composable
private fun QhMarkdownList(block: MarkdownBlock, onOpenLink: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
        block.items.forEachIndexed { index, item ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
            ) {
                val marker = when {
                    item.checked != null -> if (item.checked) "☑" else "☐"
                    block.ordered -> "${block.start + index}."
                    else -> "•"
                }
                Text(
                    marker,
                    style = MaterialTheme.typography.bodyLarge,
                    color = if (item.checked == true) Muted else Ink,
                    modifier = Modifier.widthIn(min = MarkdownListMarkerMinWidth),
                )
                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
                ) {
                    item.blocks.forEach { child -> QhMarkdownBlockView(child, onOpenLink) }
                }
            }
        }
    }
}

@Composable
private fun QhMarkdownCodeBlock(block: MarkdownBlock) {
    val clipboard = LocalClipboardManager.current
    Surface(
        color = ControlSurface,
        shape = RoundedCornerShape(QhRadius.md),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column {
            Row(
                modifier = Modifier.fillMaxWidth().padding(
                    start = QhSpacing.sm,
                    end = QhSpacing.xs,
                    top = QhSpacing.xxs,
                ),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    block.lang.ifBlank { "代码" },
                    style = MaterialTheme.typography.labelMedium,
                    color = Muted,
                    modifier = Modifier.weight(1f),
                )
                QhTextButton(onClick = {
                    clipboard.setText(AnnotatedString(block.text))
                }) { Text("复制") }
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(start = QhSpacing.sm, end = QhSpacing.sm, bottom = QhSpacing.sm),
            ) {
                Text(
                    block.text,
                    style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                    color = Ink,
                    softWrap = false,
                )
            }
        }
    }
}

@Composable
private fun QhMarkdownTable(block: MarkdownBlock, onOpenLink: (String) -> Unit) {
    Box(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState())) {
        Column {
            if (block.header.isNotEmpty()) {
                QhMarkdownTableRow(block.header, block.align, header = true, onOpenLink = onOpenLink)
            }
            block.rows.forEach { row ->
                QhMarkdownTableRow(row, block.align, header = false, onOpenLink = onOpenLink)
            }
        }
    }
}

@Composable
private fun QhMarkdownTableRow(
    cells: List<List<MarkdownInline>>,
    align: List<String>,
    header: Boolean,
    onOpenLink: (String) -> Unit,
) {
    Row(
        modifier = Modifier
            .background(if (header) ControlSurface else Color.Transparent)
            .fillMaxWidth(),
    ) {
        cells.forEachIndexed { index, cell ->
            Text(
                text = markdownText(cell, onOpenLink),
                style = MaterialTheme.typography.bodyMedium.copy(
                    fontWeight = if (header) FontWeight.SemiBold else FontWeight.Normal,
                ),
                color = Ink,
                textAlign = when (align.getOrNull(index)) {
                    "center" -> TextAlign.Center
                    "right" -> TextAlign.End
                    else -> TextAlign.Start
                },
                modifier = Modifier.width(MarkdownTableCellWidth).padding(
                    horizontal = QhSpacing.sm,
                    vertical = QhSpacing.xs,
                ),
            )
        }
    }
}

@Composable
private fun markdownText(inlines: List<MarkdownInline>, onOpenLink: (String) -> Unit): AnnotatedString {
    val linkColor = Blue
    val codeBackground = ControlSurface
    return buildAnnotatedString {
        appendMarkdownInlines(inlines, onOpenLink, linkColor, codeBackground)
    }
}

private fun AnnotatedString.Builder.appendMarkdownInlines(
    inlines: List<MarkdownInline>,
    onOpenLink: (String) -> Unit,
    linkColor: Color,
    codeBackground: Color,
) {
    inlines.forEach { inline ->
        when (inline.kind) {
            "text" -> append(inline.text)
            "strong" -> withStyle(SpanStyle(fontWeight = FontWeight.Bold)) {
                appendMarkdownInlines(inline.inlines, onOpenLink, linkColor, codeBackground)
            }
            "em" -> withStyle(SpanStyle(fontStyle = FontStyle.Italic)) {
                appendMarkdownInlines(inline.inlines, onOpenLink, linkColor, codeBackground)
            }
            "strike" -> withStyle(SpanStyle(textDecoration = TextDecoration.LineThrough)) {
                appendMarkdownInlines(inline.inlines, onOpenLink, linkColor, codeBackground)
            }
            "code" -> withStyle(
                SpanStyle(fontFamily = FontFamily.Monospace, background = codeBackground),
            ) {
                append(inline.text)
            }
            "link" -> {
                if (inline.href.isBlank()) {
                    appendMarkdownInlines(inline.inlines, onOpenLink, linkColor, codeBackground)
                } else {
                    val link = LinkAnnotation.Url(
                        inline.href,
                        TextLinkStyles(
                            style = SpanStyle(
                                color = linkColor,
                                textDecoration = TextDecoration.Underline,
                            ),
                        ),
                        object : LinkInteractionListener {
                            override fun onClick(link: LinkAnnotation) {
                                onOpenLink(inline.href)
                            }
                        },
                    )
                    withLink(link) {
                        appendMarkdownInlines(inline.inlines, onOpenLink, linkColor, codeBackground)
                    }
                }
            }
            "break" -> append("\n")
        }
    }
}

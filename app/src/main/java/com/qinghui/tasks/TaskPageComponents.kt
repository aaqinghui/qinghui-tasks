package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTextButton as TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinghui.tasks.data.TaskCategory

@Composable
internal fun TaskSectionHeader(
    title: String,
    count: Int,
    accentColor: Color,
    modifier: Modifier = Modifier,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
    expanded: Boolean? = null,
    onToggle: (() -> Unit)? = null,
    hasRowsBelow: Boolean = true,
) {
    val shape = RoundedCornerShape(
        topStart = 18.dp,
        topEnd = 18.dp,
        bottomStart = if (hasRowsBelow) 0.dp else 18.dp,
        bottomEnd = if (hasRowsBelow) 0.dp else 18.dp,
    )
    Surface(
        modifier = modifier.fillMaxWidth().then(
            if (onToggle != null) Modifier.clickable(onClick = onToggle) else Modifier,
        ),
        color = Surface,
        shape = shape,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 10.dp, top = 13.dp, bottom = 11.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(7.dp).clip(CircleShape).background(accentColor))
            Spacer(Modifier.width(8.dp))
            Text(
                title,
                color = Ink,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.width(7.dp))
            Text(count.toString(), color = Muted, style = MaterialTheme.typography.labelLarge)
            Spacer(Modifier.weight(1f))
            if (actionLabel != null && onAction != null) {
                TextButton(
                    onClick = onAction,
                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp),
                ) {
                    Text(actionLabel, style = MaterialTheme.typography.labelLarge)
                }
            }
            if (expanded != null && onToggle != null) {
                Text(
                    if (expanded) "收起" else "展开",
                    color = Muted,
                    style = MaterialTheme.typography.labelMedium,
                )
            }
        }
    }
}

@Composable
internal fun TaskSectionRow(
    isLast: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        color = Surface,
        shape = if (isLast) {
            RoundedCornerShape(bottomStart = 18.dp, bottomEnd = 18.dp)
        } else {
            RectangleShape
        },
        content = content,
    )
}

@Composable
internal fun TaskSectionEmptyRow(text: String, modifier: Modifier = Modifier) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        color = Surface,
        shape = RoundedCornerShape(bottomStart = 18.dp, bottomEnd = 18.dp),
    ) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 22.dp)) {
            Text(text, color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
        }
    }
}

@Composable
internal fun TaskCategoryBadge(categoryId: String, categories: List<TaskCategory>) {
    val category = categories.firstOrNull { it.id == categoryId } ?: return
    val tint = runCatching { Color(android.graphics.Color.parseColor(category.color)) }.getOrDefault(Blue)
    Row(
        modifier = Modifier.widthIn(max = 94.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(tint.copy(alpha = 0.11f))
            .padding(horizontal = 6.dp, vertical = 3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        if (category.icon.isNotBlank()) Text(category.icon, fontSize = 10.sp, maxLines = 1)
        Text(
            category.name,
            color = tint,
            fontSize = 10.sp,
            lineHeight = 12.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

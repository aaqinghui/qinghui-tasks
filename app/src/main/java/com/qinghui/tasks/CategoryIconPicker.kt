package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

internal data class CategoryIconOption(
    val symbol: String,
    val name: String,
)

internal object CategoryIconCatalog {
    val groups: List<Pair<String, List<CategoryIconOption>>> = listOf(
        "工作" to listOf(
            icon("💼", "公文包"),
            icon("🎯", "目标"),
            icon("📊", "数据"),
            icon("📈", "增长"),
            icon("🧑‍💻", "开发"),
            icon("🖥️", "电脑"),
            icon("📅", "日历"),
            icon("📌", "图钉"),
            icon("🛠️", "工具"),
            icon("🏢", "公司"),
        ),
        "学习" to listOf(
            icon("📚", "书籍"),
            icon("📖", "阅读"),
            icon("✏️", "铅笔"),
            icon("📝", "笔记"),
            icon("🎓", "毕业"),
            icon("🧠", "思考"),
            icon("💡", "灵感"),
            icon("🔬", "研究"),
            icon("🧪", "实验"),
            icon("🧮", "计算"),
        ),
        "生活" to listOf(
            icon("☘️", "幸运草"),
            icon("🏠", "家"),
            icon("🛒", "购物"),
            icon("🍳", "烹饪"),
            icon("☕", "咖啡"),
            icon("🧺", "家务"),
            icon("🚗", "出行"),
            icon("✈️", "旅行"),
            icon("🎵", "音乐"),
            icon("🎬", "电影"),
            icon("📷", "摄影"),
            icon("🎁", "礼物"),
        ),
        "健康" to listOf(
            icon("🏃", "跑步"),
            icon("🏋️", "健身"),
            icon("🧘", "冥想"),
            icon("🥗", "饮食"),
            icon("💊", "用药"),
            icon("😴", "睡眠"),
            icon("🩺", "健康"),
            icon("⚽", "运动"),
            icon("🚴", "骑行"),
            icon("🥾", "徒步"),
        ),
        "财务" to listOf(
            icon("💰", "储蓄"),
            icon("💳", "支付"),
            icon("🧾", "账单"),
            icon("🏦", "银行"),
            icon("🪙", "硬币"),
        ),
        "其他" to listOf(
            icon("⭐", "星标"),
            icon("❤️", "喜欢"),
            icon("🔥", "重要"),
            icon("✅", "完成"),
            icon("⏰", "时间"),
            icon("🧩", "拼图"),
            icon("🐾", "宠物"),
            icon("🌱", "成长"),
            icon("🏷️", "标签"),
        ),
    )

    val all: List<CategoryIconOption> = groups.flatMap { it.second }.distinctBy { it.symbol }

    fun nameFor(symbol: String): String =
        all.firstOrNull { it.symbol == symbol }?.name ?: "当前图标"

    private fun icon(symbol: String, name: String) = CategoryIconOption(symbol, name)
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun CategoryIconPicker(
    selectedIcon: String,
    onSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val current = CategoryIconCatalog.all.firstOrNull { it.symbol == selectedIcon }
    val custom = selectedIcon.isNotBlank() && current == null
    Column(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(max = 228.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        if (custom) {
            Text("当前图标", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 11.sp)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                CategoryIconCell(
                    option = CategoryIconOption(selectedIcon, "当前图标"),
                    selected = true,
                    onClick = { onSelect(selectedIcon) },
                )
            }
        }
        CategoryIconCatalog.groups.forEach { (group, options) ->
            Text(group, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 11.sp)
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(7.dp),
                verticalArrangement = Arrangement.spacedBy(7.dp),
            ) {
                options.forEach { option ->
                    CategoryIconCell(
                        option = option,
                        selected = option.symbol == selectedIcon,
                        onClick = { onSelect(option.symbol) },
                    )
                }
            }
            Spacer(Modifier.height(1.dp))
        }
        Text("不使用图标", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 11.sp)
        Box(
            modifier = Modifier
                .size(38.dp)
                .clip(CircleShape)
                .background(MaterialTheme.colorScheme.surfaceVariant)
                .border(
                    width = if (selectedIcon.isBlank()) 2.dp else 1.dp,
                    color = if (selectedIcon.isBlank()) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant,
                    shape = CircleShape,
                )
                .clickable { onSelect("") }
                .semantics { contentDescription = "不使用分类图标" }
                .testTag("category-icon-none"),
            contentAlignment = Alignment.Center,
        ) {
            Text("无", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 12.sp)
        }
    }
}

@Composable
private fun CategoryIconCell(
    option: CategoryIconOption,
    selected: Boolean,
    onClick: () -> Unit,
) {
    Box(
        modifier = Modifier
            .size(40.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(
                if (selected) MaterialTheme.colorScheme.primaryContainer
                else MaterialTheme.colorScheme.surfaceVariant,
            )
            .border(
                width = if (selected) 2.dp else 1.dp,
                color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant,
                shape = RoundedCornerShape(12.dp),
            )
            .clickable(onClick = onClick)
            .semantics { contentDescription = "选择图标 ${option.name}" }
            .testTag("category-icon-${option.name}")
            .padding(5.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            option.symbol,
            fontSize = 21.sp,
            lineHeight = 23.sp,
            textAlign = TextAlign.Center,
            maxLines = 1,
        )
    }
}

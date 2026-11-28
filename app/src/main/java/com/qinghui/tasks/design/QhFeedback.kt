package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.BluePressed
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.Surface as QinghuiSurface

@Composable
internal fun QhSheetHandle(
    modifier: Modifier = Modifier,
    color: Color = Line,
    topPadding: Dp = QhSpacing.xs,
) {
    Box(
        modifier.fillMaxWidth().padding(top = topPadding, bottom = QhSpacing.xxs / 2),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .width(QhControl.sheetHandleWidth)
                .height(QhControl.sheetHandleHeight)
                .clip(RoundedCornerShape(QhControl.sheetHandleHeight / 2))
                .background(color),
        )
    }
}

@Composable
internal fun QhSheetSurface(
    modifier: Modifier = Modifier,
    showDragHandle: Boolean = true,
    content: @Composable () -> Unit,
) {
    val style = qhStyle(QhRole.Sheet)
    val radius = style.corner(QhRadius.pill)
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(topStart = radius, topEnd = radius),
        color = style.accent?.soft ?: QinghuiSurface,
        tonalElevation = 0.dp,
        shadowElevation = QhElevation.sheet,
    ) {
        Column(Modifier.fillMaxWidth()) {
            if (showDragHandle) {
                Box(
                    Modifier.fillMaxWidth().padding(top = style.space(QhSpacing.xs), bottom = 2.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        Modifier
                            .width(38.dp)
                            .height(4.dp)
                            .clip(RoundedCornerShape(2.dp))
                            .background(Line),
                    )
                }
            }
            content()
        }
    }
}

@Composable
internal fun QhSnackbar(
    message: String,
    modifier: Modifier = Modifier,
    actionLabel: String? = null,
    onAction: () -> Unit = {},
) {
    val style = qhStyle(QhRole.Feedback)
    val messageColor = Ink
    val preferredAction = style.accent?.emphasis ?: BluePressed
    val actionColor = if (qhContrastRatio(preferredAction, QinghuiSurface) >= QhMinTextContrast) {
        preferredAction
    } else {
        qhReadableColor(BluePressed, QinghuiSurface, Ink)
    }
    Surface(
        modifier = modifier.fillMaxWidth().padding(horizontal = QhSpacing.md, vertical = 10.dp),
        shape = style.shape(QhRadius.lg),
        color = QinghuiSurface,
        contentColor = messageColor,
        border = BorderStroke(QhBorder.hairline, Line),
        tonalElevation = 0.dp,
        shadowElevation = QhElevation.sheet,
    ) {
        Row(
            modifier = Modifier.padding(horizontal = QhSpacing.md, vertical = style.space(QhSpacing.sm)),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            Text(
                message,
                modifier = Modifier.weight(1f),
                color = messageColor,
                style = MaterialTheme.typography.bodyMedium,
            )
            actionLabel?.let { label ->
                Text(
                    label,
                    modifier = Modifier
                        .clip(RoundedCornerShape(QhRadius.sm))
                        .heightIn(min = QhControl.minTouch)
                        .wrapContentHeight()
                        .clickable(onClick = onAction)
                        .padding(horizontal = QhSpacing.xxs, vertical = 6.dp),
                    color = actionColor,
                    fontWeight = FontWeight.SemiBold,
                    style = MaterialTheme.typography.labelLarge,
                )
            }
        }
    }
}

@Composable
internal fun QhLinearProgressIndicator(
    modifier: Modifier = Modifier,
    progress: Float? = null,
    color: Color = qhStyle(QhRole.Progress).accent?.emphasis ?: Blue,
) {
    val transition = rememberInfiniteTransition(label = "qh-linear-progress")
    val animatedFraction by transition.animateFloat(
        initialValue = 0.12f,
        targetValue = 0.82f,
        animationSpec = infiniteRepeatable(
            animation = tween(900, easing = LinearEasing),
            repeatMode = androidx.compose.animation.core.RepeatMode.Reverse,
        ),
        label = "qh-linear-progress-fraction",
    )
    val fraction = progress?.coerceIn(0f, 1f) ?: animatedFraction
    val trackColor = Line
    val style = qhStyle(QhRole.Progress)
    Canvas(modifier.fillMaxWidth().height(style.space(QhSpacing.xs))) {
        val radius = size.height / 2f
        val cap = if (style.radius == 0.dp) StrokeCap.Butt else StrokeCap.Round
        drawLine(
            color = trackColor,
            start = androidx.compose.ui.geometry.Offset(radius, size.height / 2f),
            end = androidx.compose.ui.geometry.Offset(size.width - radius, size.height / 2f),
            strokeWidth = size.height,
            cap = cap,
        )
        drawLine(
            color = color,
            start = androidx.compose.ui.geometry.Offset(radius, size.height / 2f),
            end = androidx.compose.ui.geometry.Offset(
                radius + (size.width - 2f * radius) * fraction,
                size.height / 2f,
            ),
            strokeWidth = size.height,
            cap = cap,
        )
    }
}

@Composable
internal fun QhEmptyState(
    title: String,
    body: String,
    icon: ImageVector,
    modifier: Modifier = Modifier,
) {
    val style = qhStyle(QhRole.Empty)
    Column(
        modifier = modifier.fillMaxSize().padding(horizontal = style.space(QhSpacing.xxl)),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Box(
            modifier = Modifier.size(72.dp).clip(style.shape(36.dp)).background(style.accent?.soft ?: BlueSoft),
            contentAlignment = Alignment.Center,
        ) {
            QhIcon(icon, contentDescription = null, tint = style.accent?.emphasis ?: Blue, size = QhIconSize.xl)
        }
        Spacer(Modifier.height(QhSpacing.sm))
        Text(title, color = Ink, style = MaterialTheme.typography.titleMedium)
        if (body.isNotEmpty()) Text(
            body, modifier = Modifier.padding(top = QhSpacing.xxs),
            color = Muted,
            style = MaterialTheme.typography.bodyMedium,
            textAlign = TextAlign.Center,
        )
    }
}

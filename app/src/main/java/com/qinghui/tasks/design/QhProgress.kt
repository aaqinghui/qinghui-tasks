package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.Line

@Composable
internal fun QhCircularProgressIndicator(
    modifier: Modifier = Modifier.size(24.dp),
    color: Color = qhStyle(QhRole.Progress).accent?.fill ?: Blue,
    strokeWidth: Dp = 2.dp,
) {
    val transition = rememberInfiniteTransition(label = "qh-progress")
    val angle by transition.animateFloat(
        initialValue = 0f,
        targetValue = 360f,
        animationSpec = infiniteRepeatable(
            animation = tween(900, easing = LinearEasing),
        ),
        label = "qh-progress-angle",
    )
    Canvas(modifier = modifier) {
        val stroke = Stroke(width = strokeWidth.toPx(), cap = StrokeCap.Round)
        val inset = stroke.width / 2f
        val arcSize = Size(size.width - stroke.width, size.height - stroke.width)
        drawArc(
            color = color,
            startAngle = angle,
            sweepAngle = 250f,
            useCenter = false,
            topLeft = Offset(inset, inset),
            size = arcSize,
            style = stroke,
        )
    }
}

@Composable
internal fun QhHorizontalDivider(
    modifier: Modifier = Modifier,
    thickness: Dp = 0.7.dp,
    color: Color = Line,
) {
    val style = qhStyle(QhRole.Line)
    val tint = style.accent?.emphasis?.copy(alpha = 0.34f) ?: color
    Box(modifier.fillMaxWidth().height(thickness).background(tint, style.shape(0.dp)))
}

@Composable
internal fun QhRowDivider(modifier: Modifier = Modifier) {
    if (qhLayout(QhLayout.Divider) == "inset") {
        val style = qhStyle(QhRole.Line)
        QhHorizontalDivider(modifier.padding(start = style.space(QhControl.minTouch), end = QhSpacing.sm))
    }
}

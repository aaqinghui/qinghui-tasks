// Brand progress primitives. Diameter, stroke, sweep and cycle time come from QhInteractionRules
// so both platforms animate identically; screens must use these instead of native progress.
// Harmony counterpart: components/QhProgressMotion.ets.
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
import com.qinghui.tasks.interaction.QhInteractionRules

@Composable
internal fun QhCircularProgressIndicator(
    modifier: Modifier = Modifier.size(24.dp),
    color: Color = qhStyle(QhRole.Progress).accent?.emphasis ?: Blue,
    strokeWidth: Dp = QhInteractionRules.spinnerStrokeWidth.dp,
) {
    val transition = rememberInfiniteTransition(label = "qh-progress")
    val angle by transition.animateFloat(
        initialValue = 0f,
        targetValue = 360f,
        animationSpec = infiniteRepeatable(
            animation = tween(QhInteractionRules.spinnerCycleMillis, easing = LinearEasing),
        ),
        label = "qh-progress-angle",
    )
    QhProgressArc(
        modifier = modifier,
        color = color,
        strokeWidth = strokeWidth,
        angle = { angle },
    )
}

@Composable
private fun QhProgressArc(
    modifier: Modifier,
    color: Color,
    strokeWidth: Dp,
    angle: () -> Float,
) {
    Canvas(modifier = modifier) {
        val stroke = Stroke(width = strokeWidth.toPx(), cap = StrokeCap.Round)
        val inset = stroke.width / 2f
        val arcSize = Size(size.width - stroke.width, size.height - stroke.width)
        drawArc(
            color = color,
            startAngle = angle(),
            sweepAngle = QhInteractionRules.spinnerSweepDegrees.toFloat(),
            useCenter = false,
            topLeft = Offset(inset, inset),
            size = arcSize,
            style = stroke,
        )
    }
}

@Composable
internal fun QhSpinner(
    modifier: Modifier = Modifier,
    color: Color = qhStyle(QhRole.Progress).accent?.emphasis ?: Blue,
    active: Boolean = true,
) {
    val size = modifier.size(QhInteractionRules.spinnerDiameter.dp)
    // Inactive keeps a static arc so a stopped state does not flicker to empty.
    if (active) {
        QhCircularProgressIndicator(
            modifier = size,
            color = color,
            strokeWidth = QhInteractionRules.spinnerStrokeWidth.dp,
        )
    } else {
        QhProgressArc(
            modifier = size,
            color = color,
            strokeWidth = QhInteractionRules.spinnerStrokeWidth.dp,
            angle = { 0f },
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

// Inset dividers start after the leading control; the layout key is shared with Harmony.
@Composable
internal fun QhRowDivider(modifier: Modifier = Modifier) {
    if (qhLayout(QhLayout.Divider) == "inset") {
        val style = qhStyle(QhRole.Line)
        QhHorizontalDivider(modifier.padding(start = style.space(QhControl.minTouch), end = QhSpacing.sm))
    }
}

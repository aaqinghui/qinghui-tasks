package com.qinghui.tasks.design

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.StartOffset
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Muted
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface as BubbleColor
import kotlinx.coroutines.delay
import kotlin.coroutines.coroutineContext

private const val TypingDelayMillis = 150L
private const val TypingDotCycleMillis = 900

/**
 * Assistant placeholder shown while a submitted run has not produced visible output yet.
 * It delays briefly so a fast reply does not flash an extra bubble.
 */
@Composable
internal fun QhAgentTypingIndicator(modifier: Modifier = Modifier) {
    var visible by remember { mutableStateOf(false) }
    var reduceMotion by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        reduceMotion = coroutineContext[MotionDurationScale]?.scaleFactor == 0f
        delay(TypingDelayMillis)
        visible = true
    }
    if (!visible) return
    Surface(
        modifier = modifier.testTag("agent-typing-indicator"),
        color = BubbleColor,
        shape = RoundedCornerShape(QhRadius.input),
        tonalElevation = 0.dp,
    ) {
        Row(
            modifier = Modifier
                .padding(QhSpacing.sm)
                .semantics(mergeDescendants = true) { contentDescription = "助手正在回复" },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            TypingDots(reduceMotion)
            Spacer(Modifier.width(QhSpacing.xs))
            Text("正在回复", style = MaterialTheme.typography.bodyMedium, color = MutedStrong)
        }
    }
}

@Composable
private fun TypingDots(reduceMotion: Boolean) {
    if (reduceMotion) {
        repeat(3) { Dot(0.55f) }
        return
    }
    val transition = rememberInfiniteTransition(label = "agent-typing")
    repeat(3) { index ->
        val alpha by transition.animateFloat(
            initialValue = 0.3f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(TypingDotCycleMillis / 2, easing = LinearEasing),
                repeatMode = RepeatMode.Reverse,
                initialStartOffset = StartOffset(index * (TypingDotCycleMillis / 6)),
            ),
            label = "agent-typing-dot-$index",
        )
        Dot(alpha)
    }
}

@Composable
private fun Dot(alpha: Float) {
    Box(Modifier.size(6.dp).clip(CircleShape).background(Muted.copy(alpha = alpha)))
}

package com.qinghui.tasks.design

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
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
import com.qinghui.tasks.interaction.QhInteractionRules
import kotlinx.coroutines.delay
import kotlin.coroutines.coroutineContext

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
        delay(QhInteractionRules.agentWaitDelayMillis.toLong())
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
    val phase by transition.animateFloat(
        initialValue = 0f,
        targetValue = 3f,
        animationSpec = infiniteRepeatable(
            animation = tween(QhInteractionRules.agentWaitCycleMillis, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "agent-typing-phase",
    )
    val active = phase.toInt().coerceIn(0, 2)
    repeat(3) { index ->
        val alpha by animateFloatAsState(
            targetValue = if (active == index) 1f else 0.3f,
            animationSpec = tween(QhInteractionRules.standardMillis),
            label = "agent-typing-dot-$index",
        )
        Dot(alpha)
    }
}

@Composable
private fun Dot(alpha: Float) {
    Box(Modifier.size(6.dp).clip(CircleShape).background(Muted.copy(alpha = alpha)))
}

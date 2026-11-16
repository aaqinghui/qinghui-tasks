package com.qinghui.tasks.design

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.BlueSoft
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Surface as QinghuiSurface

@Composable
internal fun QhSnackbarHost(
    hostState: SnackbarHostState,
    modifier: Modifier = Modifier,
) {
    SnackbarHost(hostState = hostState, modifier = modifier) { data ->
        Surface(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
            shape = androidx.compose.foundation.shape.RoundedCornerShape(QhRadius.lg),
            color = Ink,
            contentColor = QinghuiSurface,
            tonalElevation = 0.dp,
            shadowElevation = 8.dp,
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    data.visuals.message,
                    modifier = Modifier.weight(1f),
                    color = QinghuiSurface,
                    style = androidx.compose.material3.MaterialTheme.typography.bodyMedium,
                )
                data.visuals.actionLabel?.let { action ->
                    Text(
                        action,
                        modifier = Modifier
                            .clickable {
                                data.performAction()
                            }
                            .padding(horizontal = 4.dp, vertical = 6.dp),
                        color = BlueSoft,
                        fontWeight = FontWeight.SemiBold,
                        style = androidx.compose.material3.MaterialTheme.typography.labelLarge,
                    )
                }
            }
        }
    }
}

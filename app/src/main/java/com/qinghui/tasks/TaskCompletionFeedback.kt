package com.qinghui.tasks

import android.os.SystemClock
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.design.showQhSnackbar
import kotlinx.coroutines.delay

internal class TaskCompletionFeedbackState(
    val holdMillis: Long,
) {
    var pendingCount by mutableStateOf(0)
    private var startedAt: Long = 0L

    fun begin() {
        startedAt = SystemClock.elapsedRealtime()
    }

    suspend fun show(
        host: SnackbarHostState,
        task: Task,
        deferFeedback: Boolean,
        onUndo: () -> Unit,
    ) {
        if (deferFeedback && holdMillis > 0) {
            val remaining = holdMillis - (SystemClock.elapsedRealtime() - startedAt)
            if (remaining > 0) delay(remaining)
        }
        host.currentSnackbarData?.dismiss()
        val result = host.showQhSnackbar(
            message = "已完成「${task.title}」",
            actionLabel = "撤销",
            withDismissAction = true,
        )
        if (result == SnackbarResult.ActionPerformed) onUndo()
    }
}

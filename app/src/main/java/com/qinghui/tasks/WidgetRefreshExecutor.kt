package com.qinghui.tasks

import java.util.concurrent.Executors

internal object WidgetRefreshExecutor {
    private val executor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "qinghui-widget-refresh").apply { isDaemon = true }
    }

    fun execute(block: () -> Unit) {
        executor.execute(block)
    }
}

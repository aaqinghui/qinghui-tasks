package com.qinghui.tasks.sync

import com.qinghui.tasks.data.Task
import org.junit.Assert.assertEquals
import org.junit.Test

class HttpTaskBoardColumnTest {
    @Test
    fun keepsDoubleUnderscoresInCanonicalAndLegacyColumnIds() {
        val task = Task(id = "test", title = "任务", projectId = "test__project", kanbanStatus = "waiting__review")
        val json = task.toHttpJson(null)
        assertEquals("waiting__review", json.getString("kanbanColumnId"))
        assertEquals("waiting__review", taskFromHttp(json, 0).kanbanStatus)
        json.put("kanbanColumnId", "test__project__waiting__review")
        assertEquals("waiting__review", taskFromHttp(json, 0).kanbanStatus)
    }
}

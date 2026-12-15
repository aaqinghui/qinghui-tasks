package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.interaction.QhControlPolicy
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.time.LocalDate

/**
 * Runs the shared behavior vectors (design/parity/behavior-vectors.json) against Android.
 * The Harmony suite runs the same vectors; update the shared JSON instead of forking cases.
 */
class BehaviorVectorsTest {
    private val root = JSONObject(repoFile("design/parity/behavior-vectors.json").readText())

    @Test
    fun vectorIdsAreUniqueAcrossCategories() {
        val ids = listOf("quickAdd", "repeat", "matrix", "views", "dateLabels", "filters", "sorting", "syncPull").flatMap { category ->
            root.getJSONArray(category).objects().map { it.getString("id") }
        }

        assertEquals("vector ids must be unique", ids.size, ids.toSet().size)
    }

    @Test
    fun syncPullPagesValidateBeforeCheckpoint() {
        root.getJSONArray("syncPull").objects().forEach { vector ->
            assertEquals(vector.getString("id"), vector.getBoolean("expected"),
                com.qinghui.tasks.sync.validTaskPullPage(vector.getJSONObject("page"), vector.getLong("since")))
        }
    }

    @Test
    fun quickAddVectorsMatchProductionParser() {
        root.getJSONArray("quickAdd").objects().forEach { vector ->
            val id = vector.getString("id")
            val baseDate = LocalDate.parse(vector.optString("baseDate", root.getString("baseDate")))
            val parsed = QuickAddTextParser.parse(vector.getString("input"), baseDate)
            val expected = vector.getJSONObject("expected")

            assertEquals("$id title", expected.getString("title"), parsed.title)
            assertEquals("$id dueDate", expected.stringOrNull("dueDate"), parsed.dueDate)
            assertEquals("$id reminderTime", expected.stringOrNull("reminderTime"), parsed.reminderTime)
            assertEquals("$id priority", expected.optString("priority", "none"), parsed.priority?.wireValue ?: "none")
            assertEquals("$id tags", expected.getJSONArray("tagNames").strings(), parsed.tagNames)
            assertEquals("$id project", expected.stringOrNull("projectName"), parsed.projectName)
            assertEquals("$id advanceIgnored", expected.optBoolean("advanceIgnored", false), parsed.advanceIgnored)
        }
    }

    @Test
    fun repeatVectorsMatchProductionProjection() {
        root.getJSONArray("repeat").objects().forEach { vector ->
            val id = vector.getString("id")
            val taskJson = vector.getJSONObject("task")
            val task = Task(
                id = taskJson.getString("id"),
                title = taskJson.getString("title"),
                dueDate = taskJson.getString("dueDate"),
                dueTime = taskJson.optString("dueTime", ""),
                repeatJson = taskJson.getJSONObject("repeat").toString(),
            )
            val window = vector.getJSONObject("window")
            val occurrences = task.repeatOccurrences(
                LocalDate.parse(window.getString("start")),
                LocalDate.parse(window.getString("end")),
            )
            val expected = vector.getJSONObject("expected")

            assertEquals(
                "$id occurrence dates",
                expected.getJSONArray("occurrenceDates").strings(),
                occurrences.map { it.scheduleDate },
            )
            assertEquals(
                "$id instance dates",
                expected.getJSONArray("instanceDates").strings(),
                occurrences.map { it.repeatInstanceDate },
            )
            if (expected.has("titles")) {
                assertEquals(
                    "$id titles",
                    expected.getJSONArray("titles").strings(),
                    occurrences.map { it.title },
                )
            }
            assertEquals(
                "$id completed dates",
                expected.getJSONArray("completedDates").strings(),
                occurrences.filter { it.completed }.map { it.repeatInstanceDate },
            )
        }
    }

    @Test
    fun matrixVectorsMatchProductionClassifier() {
        root.getJSONArray("matrix").objects().forEach { vector ->
            val id = vector.getString("id")
            val referenceDate = LocalDate.parse(vector.getString("referenceDate"))
            val offset = if (vector.isNull("dueOffsetDays")) null else vector.getInt("dueOffsetDays")
            val task = Task(
                id = id,
                title = id,
                dueDate = offset?.let { referenceDate.plusDays(it.toLong()).toString() }.orEmpty(),
                priority = TaskPriority.fromWire(vector.getString("priority")),
                completed = vector.optBoolean("completed", false),
            )

            assertEquals(
                "$id quadrant",
                vector.getString("expectedQuadrant"),
                matrixQuadrant(matrixCandidate(task, vector, referenceDate), referenceDate).name,
            )
        }
    }

    @Test
    fun viewVectorsMatchFixtureCountsThroughProductionFunctions() {
        root.getJSONArray("views").objects().forEach { vector ->
            val id = vector.getString("id")
            val baseDate = LocalDate.parse(vector.getString("baseDate"))
            val fixture = JSONObject(repoFile(vector.getString("fixture")).readText())
            val tasks = fixtureTasks(fixture, vector.getString("screen"), baseDate)
            val expected = vector.getJSONObject("expected")
            when (vector.getString("screen")) {
                "today" -> {
                    val today = todayTaskOccurrences(tasks, baseDate)
                    assertEquals("$id overdue", expected.getInt("overdue"), overdueTaskOccurrences(tasks, baseDate.toString()).size)
                    assertEquals("$id active", expected.getInt("active"), today.count { !it.completed })
                    assertEquals("$id completed", expected.getInt("completed"), today.count { it.completed })
                }
                "matrix" -> {
                    val counts = tasks.groupingBy { matrixQuadrant(it, baseDate).name }.eachCount()
                    expected.keys().asSequence().forEach { quadrant ->
                        assertEquals("$id $quadrant", expected.getInt(quadrant), counts[quadrant] ?: 0)
                    }
                }
                else -> error("$id unsupported fixture screen")
            }
        }
    }

    @Test
    fun dateLabelVectorsMatchProductionFormatting() {
        root.getJSONArray("dateLabels").objects().forEach { vector ->
            val id = vector.getString("id")
            val date = vector.getString("date")
            val actual = when (vector.getString("function")) {
                "calendarAgendaDateLabel" -> calendarAgendaDateLabel(
                    date,
                    LocalDate.parse(vector.getString("baseDate")),
                )
                "todayDisplay" -> todayDisplay(date)
                else -> error("$id unsupported date label function")
            }

            assertEquals("$id label", vector.getString("expected"), actual)
        }
    }

    @Test
    fun filterVectorsMatchProductionCriteria() {
        root.getJSONArray("filters").objects().forEach { vector ->
            val id = vector.getString("id")
            val taskJson = vector.getJSONObject("task")
            val task = Task(
                id = id,
                title = id,
                dueDate = taskJson.optString("scheduleDate", ""),
                endDate = taskJson.optString("endDate", ""),
                tagIdsJson = JSONArray(taskJson.getJSONArray("tagIds").strings()).toString(),
                priority = TaskPriority.fromWire(taskJson.optString("priority", "none")),
                kanbanStatus = taskJson.optString("kanbanStatus", ""),
                categoryId = taskJson.optString("categoryId", "life"),
                projectId = taskJson.optString("projectId", "inbox"),
                completed = taskJson.optBoolean("completed", false),
                deleted = taskJson.optBoolean("deleted", false),
            )
            val criteriaJson = vector.getJSONObject("criteria")
            val criteria = TaskFilterCriteria(
                projectId = criteriaJson.optString("projectId", QhControlPolicy.filterAllSentinel),
                categoryId = criteriaJson.optString("categoryId", QhControlPolicy.filterAllSentinel),
                tagId = criteriaJson.optString("tagId", QhControlPolicy.filterAllSentinel),
                priority = criteriaJson.optString("priority", QhControlPolicy.filterAllSentinel),
                dateScope = TaskFilterDateScope.entries.firstOrNull {
                    it.name == criteriaJson.optString("dateScope", "All")
                } ?: TaskFilterDateScope.All,
                includeCompleted = criteriaJson.optBoolean("includeCompleted", false),
            )
            assertEquals(
                "$id matches",
                vector.getBoolean("expected"),
                criteria.matches(task, LocalDate.parse(vector.getString("today"))),
            )
        }
    }

    @Test
    fun sortingVectorsMatchProductionComparator() {
        root.getJSONArray("sorting").objects().forEach { vector ->
            val id = vector.getString("id")
            val tasks = vector.getJSONArray("tasks").objects().map { item ->
                Task(
                    id = item.getString("id"),
                    title = item.getString("title"),
                    dueDate = item.optString("dueDate", ""),
                    dueTime = item.optString("dueTime", ""),
                    endDate = item.optString("endDate", ""),
                    priority = TaskPriority.fromWire(item.optString("priority", "none")),
                    createdAt = item.optLong("createdAt", 0L).takeIf { it > 0L }
                        ?.let { java.time.Instant.ofEpochMilli(it).toString() }
                        .orEmpty(),
                    pinned = item.optBoolean("pinned", false),
                )
            }
            val mode = TaskSortMode.entries.first { it.name == vector.getString("mode") }
            val sorted = tasks.sortedWith(taskListComparator(mode, tasks.associateBy { it.id }))
            assertEquals(
                "$id order",
                vector.getJSONArray("expectedIds").strings(),
                sorted.map { it.id },
            )
        }
    }

    @Test
    fun exportAndroidActualResultsForComparator() {
        val results = JSONObject()
        results.put("quickAdd", JSONArray(root.getJSONArray("quickAdd").objects().map(::actualQuickAdd)))
        results.put("repeat", JSONArray(root.getJSONArray("repeat").objects().map(::actualRepeat)))
        results.put("matrix", JSONArray(root.getJSONArray("matrix").objects().map(::actualMatrix)))
        results.put("views", JSONArray(root.getJSONArray("views").objects().map(::actualView)))
        results.put("dateLabels", JSONArray(root.getJSONArray("dateLabels").objects().map(::actualDateLabel)))
        results.put("filters", JSONArray(root.getJSONArray("filters").objects().map(::actualFilter)))
        val output = JSONObject()
            .put("version", root.getInt("version"))
            .put("source", "android-jvm-test")
            .put("results", results)
        val target = File(repoRoot(), "app/build/test-results/behavior-vectors-android.json")
        target.parentFile?.mkdirs()
        target.writeText(output.toString(2) + "\n")
    }

    private fun actualQuickAdd(vector: JSONObject): JSONObject {
        val baseDate = LocalDate.parse(vector.optString("baseDate", root.getString("baseDate")))
        val parsed = QuickAddTextParser.parse(vector.getString("input"), baseDate)
        return JSONObject()
            .put("id", vector.getString("id"))
            .put("actual", JSONObject()
                .put("title", parsed.title)
                .put("dueDate", parsed.dueDate ?: JSONObject.NULL)
                .put("reminderTime", parsed.reminderTime ?: JSONObject.NULL)
                .put("priority", parsed.priority?.wireValue ?: "none")
                .put("tagNames", JSONArray(parsed.tagNames))
                .put("projectName", parsed.projectName ?: JSONObject.NULL)
                .put("advanceIgnored", parsed.advanceIgnored))
    }

    private fun actualRepeat(vector: JSONObject): JSONObject {
        val taskJson = vector.getJSONObject("task")
        val task = Task(
            id = taskJson.getString("id"),
            title = taskJson.getString("title"),
            dueDate = taskJson.getString("dueDate"),
            dueTime = taskJson.optString("dueTime", ""),
            repeatJson = taskJson.getJSONObject("repeat").toString(),
        )
        val window = vector.getJSONObject("window")
        val occurrences = task.repeatOccurrences(
            LocalDate.parse(window.getString("start")),
            LocalDate.parse(window.getString("end")),
        )
        return JSONObject()
            .put("id", vector.getString("id"))
            .put("actual", JSONObject()
                .put("occurrenceDates", JSONArray(occurrences.map { it.scheduleDate }))
                .put("instanceDates", JSONArray(occurrences.map { it.repeatInstanceDate }))
                .put("titles", JSONArray(occurrences.map { it.title }))
                .put("completedDates", JSONArray(occurrences.filter { it.completed }.map { it.repeatInstanceDate })))
    }

    private fun matrixCandidate(task: Task, vector: JSONObject, date: LocalDate): Task {
        val repeat = vector.optJSONObject("repeat") ?: return task
        return requireNotNull(matrixDisplayTask(task.copy(repeatJson = repeat.toString()), date))
    }

    private fun actualMatrix(vector: JSONObject): JSONObject {
        val referenceDate = LocalDate.parse(vector.getString("referenceDate"))
        val offset = if (vector.isNull("dueOffsetDays")) null else vector.getInt("dueOffsetDays")
        val task = Task(
            id = vector.getString("id"),
            title = vector.getString("id"),
            dueDate = offset?.let { referenceDate.plusDays(it.toLong()).toString() }.orEmpty(),
            priority = TaskPriority.fromWire(vector.getString("priority")),
            completed = vector.optBoolean("completed", false),
        )
        return JSONObject()
            .put("id", vector.getString("id"))
            .put("actual", JSONObject().put("quadrant", matrixQuadrant(matrixCandidate(task, vector, referenceDate), referenceDate).name))
    }

    private fun actualView(vector: JSONObject): JSONObject {
        val baseDate = LocalDate.parse(vector.getString("baseDate"))
        val fixture = JSONObject(repoFile(vector.getString("fixture")).readText())
        val tasks = fixtureTasks(fixture, vector.getString("screen"), baseDate)
        val actual = JSONObject()
        when (vector.getString("screen")) {
            "today" -> {
                val today = todayTaskOccurrences(tasks, baseDate)
                actual
                    .put("overdue", overdueTaskOccurrences(tasks, baseDate.toString()).size)
                    .put("active", today.count { !it.completed })
                    .put("completed", today.count { it.completed })
            }
            "matrix" -> {
                val counts = tasks.groupingBy { matrixQuadrant(it, baseDate).name }.eachCount()
                counts.forEach { (quadrant, count) -> actual.put(quadrant, count) }
            }
            else -> error("unsupported fixture screen")
        }
        return JSONObject().put("id", vector.getString("id")).put("actual", actual)
    }

    private fun actualFilter(vector: JSONObject): JSONObject {
        val taskJson = vector.getJSONObject("task")
        val task = Task(
            id = vector.getString("id"),
            title = vector.getString("id"),
            dueDate = taskJson.optString("scheduleDate", ""),
            endDate = taskJson.optString("endDate", ""),
            tagIdsJson = JSONArray(taskJson.getJSONArray("tagIds").strings()).toString(),
            priority = TaskPriority.fromWire(taskJson.optString("priority", "none")),
            kanbanStatus = taskJson.optString("kanbanStatus", ""),
            categoryId = taskJson.optString("categoryId", "life"),
            projectId = taskJson.optString("projectId", "inbox"),
            completed = taskJson.optBoolean("completed", false),
            deleted = taskJson.optBoolean("deleted", false),
        )
        val criteriaJson = vector.getJSONObject("criteria")
        val criteria = TaskFilterCriteria(
            projectId = criteriaJson.optString("projectId", QhControlPolicy.filterAllSentinel),
            categoryId = criteriaJson.optString("categoryId", QhControlPolicy.filterAllSentinel),
            tagId = criteriaJson.optString("tagId", QhControlPolicy.filterAllSentinel),
            priority = criteriaJson.optString("priority", QhControlPolicy.filterAllSentinel),
            dateScope = TaskFilterDateScope.entries.firstOrNull {
                it.name == criteriaJson.optString("dateScope", "All")
            } ?: TaskFilterDateScope.All,
            includeCompleted = criteriaJson.optBoolean("includeCompleted", false),
        )
        return JSONObject().put("id", vector.getString("id")).put(
            "actual",
            JSONObject().put("matches", criteria.matches(task, LocalDate.parse(vector.getString("today")))),
        )
    }

    private fun actualDateLabel(vector: JSONObject): JSONObject {
        val date = vector.getString("date")
        val label = when (vector.getString("function")) {
            "calendarAgendaDateLabel" -> calendarAgendaDateLabel(
                date,
                LocalDate.parse(vector.getString("baseDate")),
            )
            "todayDisplay" -> todayDisplay(date)
            else -> error("unsupported date label function")
        }
        return JSONObject().put("id", vector.getString("id")).put("actual", JSONObject().put("label", label))
    }

    private fun fixtureTasks(fixture: JSONObject, screen: String, baseDate: LocalDate): List<Task> {
        val tasks = fixture.getJSONArray("tasks").objects().associateBy { it.getString("id") }
        val screenIds = fixture.getJSONObject("screens").getJSONArray(screen).strings()
        return screenIds.map { id ->
            val json = tasks[id] ?: error("fixture screen '$screen' references missing task '$id'")
            val offset = if (json.isNull("dueOffsetDays")) null else json.getInt("dueOffsetDays")
            Task(
                id = id,
                title = json.getString("title"),
                dueDate = offset?.let { baseDate.plusDays(it.toLong()).toString() }.orEmpty(),
                dueTime = json.optString("time", ""),
                priority = TaskPriority.fromWire(json.optString("priority", "none")),
                completed = json.optBoolean("completed", false),
            )
        }
    }

    private fun repoFile(path: String): File {
        return File(repoRoot(), path)
    }

    private fun repoRoot(): File {
        var directory: File? = File(requireNotNull(System.getProperty("user.dir"))).absoluteFile
        repeat(6) {
            if (File(requireNotNull(directory), "design/parity/behavior-vectors.json").isFile) {
                return requireNotNull(directory)
            }
            directory = directory?.parentFile
        }
        error("repository root not found")
    }

    private fun JSONObject.stringOrNull(name: String): String? =
        if (isNull(name)) null else optString(name)

    private fun JSONArray.objects(): List<JSONObject> =
        (0 until length()).map { getJSONObject(it) }

    private fun JSONArray.strings(): List<String> =
        (0 until length()).map { getString(it) }
}

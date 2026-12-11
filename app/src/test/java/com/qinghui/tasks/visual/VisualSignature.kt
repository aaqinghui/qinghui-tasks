package com.qinghui.tasks.visual

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Small, Git-friendly visual baseline: a perceptual hash plus a coarse colour
 * grid and system-bar colours. Screenshots stay in build outputs; only the
 * signature JSON is committed.
 */
internal object VisualSignature {
    private const val GRID = 16
    private const val HASH_SIDE = 8
    private const val MAX_HASH_DISTANCE = 20
    private const val MAX_CELL_DELTA = 40
    private const val MAX_REGION_DELTA = 20

    fun check(scene: String, screenshot: File) {
        val actual = signature(scene, screenshot)
        val baselineFile = File("src/test/resources/visual/$scene.json")
        val reportDir = File("build/reports/visual").apply { mkdirs() }
        reportDir.resolve("$scene.json").writeText(actual.toString())
        screenshot.copyTo(reportDir.resolve("$scene.png"), overwrite = true)
        if (System.getenv("QH_VISUAL_UPDATE") == "1") {
            baselineFile.parentFile?.mkdirs()
            baselineFile.writeText(actual.toString())
            println("updated visual baseline ${baselineFile.path}")
            return
        }
        check(baselineFile.isFile) {
            "缺少视觉基线 ${baselineFile.path}；先运行 QH_VISUAL_UPDATE=1 ./gradlew :app:testDebugUnitTest --tests '*VisualRegressionTest'"
        }
        val expected = JSONObject(baselineFile.readText())
        val problems = compare(expected, actual)
        check(problems.isEmpty()) {
            buildString {
                append("视觉回归失败：$scene\n")
                problems.forEach { append("- ").append(it).append('\n') }
                append("实际截图：${reportDir.resolve("$scene.png").path}")
            }
        }
        println("visual ok $scene")
    }

    fun checkSemantics(scene: String, tree: String) {
        val baselineFile = File("src/test/resources/visual/$scene.semantics.txt")
        val reportDir = File("build/reports/visual").apply { mkdirs() }
        val normalized = normalizeSemantics(tree).trimEnd() + "\n"
        reportDir.resolve("$scene.semantics.txt").writeText(normalized)
        if (System.getenv("QH_VISUAL_UPDATE") == "1") {
            baselineFile.parentFile?.mkdirs()
            baselineFile.writeText(normalized)
            println("updated semantics baseline ${baselineFile.path}")
            return
        }
        check(baselineFile.isFile) {
            "缺少语义基线 ${baselineFile.path}；先运行 QH_VISUAL_UPDATE=1"
        }
        val expected = baselineFile.readText()
        check(expected == normalized) {
            val expectedLines = expected.lines()
            val actualLines = normalized.lines()
            val index = expectedLines.indices.firstOrNull { it >= actualLines.size || expectedLines[it] != actualLines[it] }
                ?: actualLines.indices.firstOrNull { it >= expectedLines.size }
                ?: 0
            buildString {
                append("语义树回归失败：$scene（第 ${index + 1} 行起不同）\n")
                append("- 期望：").append(expectedLines.getOrNull(index).orEmpty()).append('\n')
                append("- 实际：").append(actualLines.getOrNull(index).orEmpty()).append('\n')
                append("实际语义树：${reportDir.resolve("$scene.semantics.txt").path}")
            }
        }
        println("semantics ok $scene")
    }

    private fun normalizeSemantics(tree: String): String = tree
        .replace(Regex("@[0-9a-fA-F]{4,}"), "@id")
        .replace(Regex("Node #\\d+"), "Node #node")
        .replace(Regex("l=([0-9.]+), t=([0-9.]+), r=([0-9.]+), b=([0-9.]+)")) { match ->
            val values = (1..4).map { index ->
                (match.groupValues[index].toDouble() / 4.0).roundToInt() * 4
            }
            "l=${values[0]}, t=${values[1]}, r=${values[2]}, b=${values[3]}"
        }

    private fun signature(scene: String, screenshot: File): JSONObject {
        val image = BitmapFactory.decodeFile(screenshot.path) ?: error("无法读取截图 ${screenshot.path}")
        return JSONObject()
            .put("version", 1)
            .put("scene", scene)
            .put("width", image.width)
            .put("height", image.height)
            .put("dhash", dhash(image))
            .put("grid", JSONArray().apply {
                for (row in grid(image)) {
                    put(JSONArray().apply {
                        for (pixel in row) put(JSONArray(pixel))
                    })
                }
            })
            .put("regions", JSONObject().apply {
                put("status", JSONArray(region(image, 0.0, 0.06)))
                put("content", JSONArray(region(image, 0.12, 0.88)))
                put("navigation", JSONArray(region(image, 0.95, 1.0)))
            })
    }

    private fun compare(expected: JSONObject, actual: JSONObject): List<String> {
        val problems = mutableListOf<String>()
        if (expected.getInt("width") != actual.getInt("width") ||
            expected.getInt("height") != actual.getInt("height")
        ) {
            problems += "尺寸不一致：${expected.getInt("width")}x${expected.getInt("height")} != " +
                "${actual.getInt("width")}x${actual.getInt("height")}"
        }
        val distance = hashDistance(expected.getString("dhash"), actual.getString("dhash"))
        if (distance > MAX_HASH_DISTANCE) problems += "感知哈希差异过大：$distance > $MAX_HASH_DISTANCE"

        val expectedGrid = expected.getJSONArray("grid")
        val actualGrid = actual.getJSONArray("grid")
        var maxCell = 0
        var maxCellAt = ""
        for (row in 0 until minOf(expectedGrid.length(), actualGrid.length())) {
            val left = expectedGrid.getJSONArray(row)
            val right = actualGrid.getJSONArray(row)
            for (column in 0 until minOf(left.length(), right.length())) {
                val leftPixel = left.getJSONArray(column)
                val rightPixel = right.getJSONArray(column)
                for (channel in 0 until 3) {
                    val delta = abs(leftPixel.getInt(channel) - rightPixel.getInt(channel))
                    if (delta > maxCell) {
                        maxCell = delta
                        maxCellAt = "($row,$column) 通道 $channel"
                    }
                }
            }
        }
        if (maxCell > MAX_CELL_DELTA) problems += "颜色网格差异过大：$maxCellAt 差 $maxCell > $MAX_CELL_DELTA"

        val expectedRegions = expected.getJSONObject("regions")
        val actualRegions = actual.getJSONObject("regions")
        for (name in listOf("status", "content", "navigation")) {
            if (!expectedRegions.has(name) || !actualRegions.has(name)) {
                problems += "缺少区域颜色：$name"
                continue
            }
            val left = expectedRegions.getJSONArray(name)
            val right = actualRegions.getJSONArray(name)
            val delta = (0 until 3).maxOf { channel ->
                abs(left.getInt(channel) - right.getInt(channel))
            }
            if (delta > MAX_REGION_DELTA) problems += "区域 $name 颜色差异过大：$delta > $MAX_REGION_DELTA"
        }
        return problems
    }

    private fun dhash(image: Bitmap): String {
        val small = Bitmap.createScaledBitmap(image, HASH_SIDE + 1, HASH_SIDE, true)
        var value = 0L
        for (row in 0 until HASH_SIDE) {
            for (column in 0 until HASH_SIDE) {
                val left = luminance(small.getPixel(column, row))
                val right = luminance(small.getPixel(column + 1, row))
                value = (value shl 1) or if (left > right) 1L else 0L
            }
        }
        return value.toString(16).padStart(16, '0')
    }

    private fun grid(image: Bitmap): List<List<List<Int>>> {
        val small = Bitmap.createScaledBitmap(image, GRID, GRID, true)
        return (0 until GRID).map { row ->
            (0 until GRID).map { column ->
                val rgb = small.getPixel(column, row)
                listOf((rgb shr 16) and 0xFF, (rgb shr 8) and 0xFF, rgb and 0xFF)
            }
        }
    }

    private fun region(image: Bitmap, top: Double, bottom: Double): List<Int> {
        val y0 = (image.height * top).toInt().coerceIn(0, image.height - 1)
        val y1 = (image.height * bottom).toInt().coerceIn(y0 + 1, image.height)
        var red = 0L
        var green = 0L
        var blue = 0L
        var count = 0L
        for (y in y0 until y1) {
            for (x in 0 until image.width) {
                val rgb = image.getPixel(x, y)
                red += ((rgb shr 16) and 0xFF).toLong()
                green += ((rgb shr 8) and 0xFF).toLong()
                blue += (rgb and 0xFF).toLong()
                count++
            }
        }
        return listOf((red / count).toInt(), (green / count).toInt(), (blue / count).toInt())
    }

    private fun luminance(rgb: Int): Int {
        val red = (rgb shr 16) and 0xFF
        val green = (rgb shr 8) and 0xFF
        val blue = rgb and 0xFF
        return (red * 299 + green * 587 + blue * 114) / 1000
    }

    private fun hashDistance(left: String, right: String): Int =
        java.lang.Long.bitCount(left.toLong(16) xor right.toLong(16))
}

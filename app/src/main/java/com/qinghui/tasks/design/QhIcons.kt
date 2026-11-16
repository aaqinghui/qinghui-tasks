package com.qinghui.tasks.design

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.EventNote
import androidx.compose.material.icons.filled.AccessTime
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.CloudSync
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.DeleteOutline
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.LightMode
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.SettingsSuggest
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SystemUpdate
import androidx.compose.material.icons.filled.TaskAlt
import androidx.compose.material.icons.filled.Today
import androidx.compose.material.icons.filled.Tune
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.dp

/**
 * Semantic icon entry point. High-frequency icons come from design/icons/svg;
 * remaining Material mappings are temporary and tracked by qh_usage_audit.sh.
 */
internal object QhIcons {
    object AutoMirrored {
        object Filled {
            val ArrowBack: ImageVector = QhArrowBack
            val EventNote: ImageVector = Icons.AutoMirrored.Filled.EventNote
            val Label: ImageVector = QhTag
        }
    }

    object Filled {
        val AccessTime: ImageVector = Icons.Filled.AccessTime
        val Add: ImageVector = QhAdd
        val ArrowDownward: ImageVector = QhArrowDown
        val ArrowUpward: ImageVector = QhArrowUp
        val CalendarMonth: ImageVector = QhCalendar
        val Check: ImageVector = QhCheck
        val CheckCircle: ImageVector = Icons.Filled.CheckCircle
        val Checklist: ImageVector = QhChecklist
        val ChevronLeft: ImageVector = Icons.Filled.ChevronLeft
        val ChevronRight: ImageVector = Icons.Filled.ChevronRight
        val Close: ImageVector = QhClose
        val CloudSync: ImageVector = Icons.Filled.CloudSync
        val DarkMode: ImageVector = Icons.Filled.DarkMode
        val DeleteOutline: ImageVector = Icons.Filled.DeleteOutline
        val Edit: ImageVector = Icons.Filled.Edit
        val FilterAlt: ImageVector = QhFilter
        val Flag: ImageVector = Icons.Filled.Flag
        val FolderOpen: ImageVector = Icons.Filled.FolderOpen
        val GridView: ImageVector = QhMatrix
        val Inbox: ImageVector = QhInbox
        val Info: ImageVector = Icons.Filled.Info
        val KeyboardArrowDown: ImageVector = Icons.Filled.KeyboardArrowDown
        val KeyboardArrowUp: ImageVector = Icons.Filled.KeyboardArrowUp
        val LightMode: ImageVector = Icons.Filled.LightMode
        val Link: ImageVector = QhLink
        val List: ImageVector = QhList
        val Menu: ImageVector = QhMenu
        val MoreVert: ImageVector = QhMoreVertical
        val Notifications: ImageVector = QhReminder
        val Palette: ImageVector = Icons.Filled.Palette
        val PushPin: ImageVector = QhPin
        val Refresh: ImageVector = Icons.Filled.Refresh
        val Remove: ImageVector = Icons.Filled.Remove
        val Repeat: ImageVector = QhRepeat
        val Search: ImageVector = QhSearch
        val Sell: ImageVector = QhTag
        val Settings: ImageVector = QhSettings
        val SettingsSuggest: ImageVector = Icons.Filled.SettingsSuggest
        val SkipNext: ImageVector = Icons.Filled.SkipNext
        val Sort: ImageVector = QhSort
        val SystemUpdate: ImageVector = Icons.Filled.SystemUpdate
        val TaskAlt: ImageVector = Icons.Filled.TaskAlt
        val Today: ImageVector = Icons.Filled.Today
        val Tune: ImageVector = Icons.Filled.Tune
    }

    object Outlined {
        val CalendarMonth: ImageVector = QhCalendar
        val Checklist: ImageVector = QhList
        val GridView: ImageVector = QhMatrix
    }
}

private fun qhStrokeIcon(
    name: String,
    pathData: String,
    autoMirror: Boolean = false,
): ImageVector = ImageVector.Builder(
    name = name,
    defaultWidth = 24.dp,
    defaultHeight = 24.dp,
    viewportWidth = 24f,
    viewportHeight = 24f,
    autoMirror = autoMirror,
).apply {
    addPath(
        pathData = PathParser().parsePathString(pathData).toNodes(),
        fill = null,
        stroke = SolidColor(Color.Black),
        strokeLineWidth = 2f,
        strokeLineCap = StrokeCap.Round,
        strokeLineJoin = StrokeJoin.Round,
    )
}.build()

private val QhMenu = qhStrokeIcon("menu", "M4 7h16M4 12h16M4 17h16")
private val QhSearch = qhStrokeIcon("search", "M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14ZM16.5 16.5 21 21")
private val QhMoreVertical = qhStrokeIcon("more_vertical", "M12 5v.01M12 12v.01M12 19v.01")
private val QhArrowBack = qhStrokeIcon("arrow_back", "M20 12H5M11 6l-6 6 6 6", autoMirror = true)
private val QhClose = qhStrokeIcon("close", "M6 6l12 12M18 6 6 18")
private val QhAdd = qhStrokeIcon("add", "M12 5v14M5 12h14")
private val QhCheck = qhStrokeIcon("check", "M5 12.5 9.5 17 19 7")
private val QhCalendar = qhStrokeIcon("calendar", "M4 6.5h16v14H4zM8 3.5v5M16 3.5v5M4 10.5h16")
private val QhInbox = qhStrokeIcon("inbox", "M4 4.5h16v15H4zM4 14h5l1.5 2h3l1.5-2h5")
private val QhList = qhStrokeIcon("list", "M4 6v.01M4 12v.01M4 18v.01M8 6h12M8 12h12M8 18h12")
private val QhChecklist = qhStrokeIcon("checklist", "M3 6l2 2 4-4M12 6h9M3 14l2 2 4-4M12 14h9")
private val QhTag = qhStrokeIcon("tag", "M20 12l-8 8-8-8V4h8l8 8zM7.5 7.5v.01")
private val QhSettings = qhStrokeIcon(
    "settings",
    "M9.5 3.5h5l.6 2.1 1.9.8 1.8-1.1 2.5 4.3-1.6 1.4v2l1.6 1.4-2.5 4.3-1.8-1.1-1.9.8-.6 2.1h-5l-.6-2.1-1.9-.8-1.8 1.1-2.5-4.3 1.6-1.4v-2L2.7 9.6l2.5-4.3 1.8 1.1 1.9-.8.6-2.1zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z",
)
private val QhFilter = qhStrokeIcon("filter", "M4 5h16l-6.2 7.2V18l-3.6 2v-7.8L4 5z")
private val QhSort = qhStrokeIcon("sort", "M4 6h10M4 12h7M4 18h4M17 5v14M14 16l3 3 3-3")
private val QhRepeat = qhStrokeIcon(
    "repeat",
    "M17 3l3 3-3 3M20 6H7a3 3 0 0 0-3 3v1M7 21l-3-3 3-3M4 18h13a3 3 0 0 0 3-3v-1",
)
private val QhReminder = qhStrokeIcon("reminder", "M18 9a6 6 0 0 0-12 0c0 6-2 7-2 9h16c0-2-2-3-2-9M10 21h4")
private val QhPin = qhStrokeIcon("pin", "M9 3.5h6M12 3.5v6M8 9.5h8l2 4H6l2-4zM12 13.5V21")
private val QhLink = qhStrokeIcon(
    "link",
    "M10.5 13.5a4 4 0 0 0 5.7 0l2.3-2.3a4 4 0 0 0-5.7-5.7l-1.2 1.2M13.5 10.5a4 4 0 0 0-5.7 0l-2.3 2.3a4 4 0 0 0 5.7 5.7l1.2-1.2",
)
private val QhMatrix = qhStrokeIcon("matrix", "M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z")
private val QhArrowUp = qhStrokeIcon("arrow_up", "M12 20V4M6 10l6-6 6 6")
private val QhArrowDown = qhStrokeIcon("arrow_down", "M12 4v16M18 14l-6 6-6-6")

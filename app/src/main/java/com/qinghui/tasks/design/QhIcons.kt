package com.qinghui.tasks.design

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.dp

/** Semantic icon entry point backed only by design/icons/svg path data. */
internal object QhIcons {
    object AutoMirrored {
        object Filled {
            val ArrowBack: ImageVector = QhArrowBack
            val EventNote: ImageVector = QhEventNote
            val Label: ImageVector = QhTag
        }
    }

    object Filled {
        val AccessTime: ImageVector = QhTime
        val Add: ImageVector = QhAdd
        val ArrowDownward: ImageVector = QhArrowDown
        val ArrowUpward: ImageVector = QhArrowUp
        val CalendarMonth: ImageVector = QhCalendar
        val Check: ImageVector = QhCheck
        val CheckCircle: ImageVector = QhCompleted
        val Checklist: ImageVector = QhChecklist
        val ChevronLeft: ImageVector = QhChevronLeft
        val ChevronRight: ImageVector = QhChevronRight
        val Close: ImageVector = QhClose
        val CloudSync: ImageVector = QhCloudSync
        val DarkMode: ImageVector = QhDarkMode
        val DeleteOutline: ImageVector = QhDelete
        val Edit: ImageVector = QhEdit
        val FilterAlt: ImageVector = QhFilter
        val Flag: ImageVector = QhFlag
        val FolderOpen: ImageVector = QhFolderOpen
        val GridView: ImageVector = QhMatrix
        val Inbox: ImageVector = QhInbox
        val Info: ImageVector = QhInfo
        val KeyboardArrowDown: ImageVector = QhChevronDown
        val KeyboardArrowUp: ImageVector = QhChevronUp
        val LightMode: ImageVector = QhLightMode
        val Link: ImageVector = QhLink
        val List: ImageVector = QhList
        val Menu: ImageVector = QhMenu
        val MoreVert: ImageVector = QhMoreVertical
        val Notifications: ImageVector = QhReminder
        val Palette: ImageVector = QhPalette
        val PushPin: ImageVector = QhPin
        val Refresh: ImageVector = QhRefresh
        val Remove: ImageVector = QhRemove
        val Repeat: ImageVector = QhRepeat
        val Search: ImageVector = QhSearch
        val Sell: ImageVector = QhTag
        val Settings: ImageVector = QhSettings
        val SettingsSuggest: ImageVector = QhSettingsSuggest
        val SkipNext: ImageVector = QhSkipNext
        val Sort: ImageVector = QhSort
        val SystemUpdate: ImageVector = QhSystemUpdate
        val TaskAlt: ImageVector = QhTaskAlt
        val Today: ImageVector = QhToday
        val Tune: ImageVector = QhTune
        val Visibility: ImageVector = QhVisibility
        val VisibilityOff: ImageVector = QhVisibilityOff
    }

    object Outlined {
        val Person: ImageVector = qhStrokeIcon("person", "M12 3.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7ZM4.5 20v-1a7.5 5.5 0 0 1 15 0v1")
        val CalendarMonth: ImageVector = QhCalendar
        val Checklist: ImageVector = QhList
        val GridView: ImageVector = QhMatrix
        val Assistant: ImageVector = qhStrokeIcon(
            "assistant",
            "M12 3.5 13.7 8.3 18.5 10 13.7 11.7 12 16.5 10.3 11.7 5.5 10 10.3 8.3 12 3.5Z" +
                "M18.5 14.5 19.3 16.7 21.5 17.5 19.3 18.3 18.5 20.5 17.7 18.3 15.5 17.5 17.7 16.7 18.5 14.5Z",
        )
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
private val QhEventNote = qhStrokeIcon(
    "event_note",
    "M5 4h14v16H5zM8 2.5v3M16 2.5v3M8 9h8M8 13h8M8 17h5",
)
private val QhTime = qhStrokeIcon("time", "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M12 7v5l3 2")
private val QhCompleted = qhStrokeIcon(
    "completed",
    "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M8 12.5l2.5 2.5L16 9.5",
)
private val QhChevronLeft = qhStrokeIcon("chevron_left", "M15 5l-7 7 7 7")
private val QhChevronRight = qhStrokeIcon("chevron_right", "M9 5l7 7-7 7")
private val QhCloudSync = qhStrokeIcon(
    "cloud_sync",
    "M7 18h10a4 4 0 0 0 .7-7.94A6 6 0 0 0 6.2 9.5 4.5 4.5 0 0 0 7 18zM9 13h6M11 11l-2 2 2 2M13 15l2-2-2-2",
)
private val QhDarkMode = qhStrokeIcon("dark_mode", "M20 14.5A8 8 0 0 1 9.5 4 8.5 8.5 0 1 0 20 14.5z")
private val QhDelete = qhStrokeIcon(
    "delete",
    "M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14M10 11v6M14 11v6",
)
private val QhEdit = qhStrokeIcon("edit", "M4 20l4.5-1L20 7.5 16.5 4 5 15.5 4 20zM14.5 6l3.5 3.5")
private val QhFlag = qhStrokeIcon("flag", "M5 21V4M5 4h12l-2 4 2 4H5")
private val QhFolderOpen = qhStrokeIcon("folder_open", "M3 6h7l2 2h9v11H3zM3 9h18")
private val QhInfo = qhStrokeIcon("info", "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M12 11v5M12 8v.01")
private val QhChevronDown = qhStrokeIcon("chevron_down", "M5 9l7 7 7-7")
private val QhChevronUp = qhStrokeIcon("chevron_up", "M5 15l7-7 7 7")
private val QhLightMode = qhStrokeIcon(
    "light_mode",
    "M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M19.1 4.9l-1.4 1.4M6.3 17.7l-1.4 1.4",
)
private val QhPalette = qhStrokeIcon(
    "palette",
    "M12 3a9 9 0 1 0 0 18h1.5a2.5 2.5 0 0 0 0-5H13a2 2 0 0 1 0-4h3.5A4.5 4.5 0 0 0 21 7.5 9 9 0 0 0 12 3zM7.5 9.5v.01M9.5 6.5v.01M14 6.5v.01",
)
private val QhRefresh = qhStrokeIcon("refresh", "M20 11a8 8 0 1 0-2.3 6.7M20 4v7h-7")
private val QhRemove = qhStrokeIcon("remove", "M5 12h14")
private val QhSettingsSuggest = qhStrokeIcon(
    "settings_suggest",
    "M9.5 4h4l.5 1.8 1.4.6 1.5-.8 2 3.4-1.3 1.1v1.4l1.3 1.1-2 3.4-1.5-.8-1.4.6-.5 1.8h-4l-.5-1.8-1.4-.6-1.5.8-2-3.4 1.3-1.1V11l-1.3-1.1 2-3.4 1.5.8 1.4-.6.5-1.8zM11.5 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM20 2.5l.5 1.3L21.8 4.5l-1.3.5L20 6.3l-.5-1.3-1.3-.5 1.3-.5.5-1.5z",
)
private val QhSkipNext = qhStrokeIcon("skip_next", "M5 5l8 7-8 7V5zM17 5v14")
private val QhSystemUpdate = qhStrokeIcon("system_update", "M12 3v12M8 11l4 4 4-4M4 17v3h16v-3")
private val QhTaskAlt = qhStrokeIcon("task_alt", "M21 11.1V12a9 9 0 1 1-5.3-8.2M7 12l3 3 10-10")
private val QhToday = qhStrokeIcon(
    "today",
    "M4 6.5h16v14H4zM8 3.5v5M16 3.5v5M4 10.5h16M12 14a2 2 0 1 0 0 4 2 2 0 0 0 0-4",
)
private val QhTune = qhStrokeIcon(
    "tune",
    "M4 6h5M11 6h9M4 12h9M17 12h3M4 18h3M11 18h9M9 3v6M15 9v6M7 15v6",
)
private val QhVisibility = qhStrokeIcon(
    "visibility",
    "M2.5 12s3.5-6 9.5-6 9.5 6 9.5 6-3.5 6-9.5 6S2.5 12 2.5 12M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6",
)
private val QhVisibilityOff = qhStrokeIcon(
    "visibility_off",
    "M3 3l18 18M10.6 10.7a2 2 0 0 0 2.7 2.7M9.9 5.2A10.8 10.8 0 0 1 12 5c6 0 9.5 7 9.5 7a17 17 0 0 1-2.2 3.2M6.2 6.3C3.9 8 2.5 12 2.5 12s3.5 7 9.5 7c1.2 0 2.3-.3 3.4-.7",
)

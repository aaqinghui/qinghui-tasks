package com.qinghui.tasks

internal enum class TaskTab(val title: String) {
    Inbox("收集箱"),
    Today("今天"),
    Upcoming("未来 7 天"),
    Lists("清单"),
    Matrix("矩阵"),
    Calendar("日历"),
}

internal enum class CalendarViewMode(val title: String) {
    List("列表"),
    Year("年"),
    Month("月"),
    Week("周"),
    ThreeDay("3日"),
    Day("日"),
}

internal enum class CalendarMonthStyle(val title: String) {
    Compact("简约"),
    Schedule("日程"),
}

internal enum class TaskSortMode(val title: String) {
    Date("日期"),
    Priority("优先级"),
    Created("创建时间"),
    Title("标题"),
    Manual("手动排序"),
}

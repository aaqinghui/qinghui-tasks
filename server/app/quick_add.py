from __future__ import annotations

import re
from dataclasses import dataclass, field
from datetime import date, datetime, time, timedelta
from zoneinfo import ZoneInfo

from .schemas import TaskCreate


_ISO_DATE = re.compile(r"(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)")
_CHINESE_DATE = re.compile(r"(?:(\d{4})年)?(\d{1,2})月(\d{1,2})[日号]?")
_NEXT_MONTH_DATE = re.compile(r"下个?月\s*(\d{1,2})[日号]?")
_MONTH_END = re.compile(r"下个?月底|这个月底|本月底|月底")
_RELATIVE_DATE = re.compile(r"大后天|后天|明天|明早|今晚|今天")
_RELATIVE_DAYS = re.compile(r"(?<!\d)(\d{1,3})\s*天后")
_WEEKDAY = re.compile(r"(下下|下|本|这)?(?:周|星期)([一二三四五六日天])")
_WEEKEND = re.compile(r"(下|本|这)?周末")
_CLOCK_TIME = re.compile(
    r"(?:(上午|下午|晚上|中午|早上|早晨|凌晨)\s*)?(?<!\d)(\d{1,2})\s*[:：]\s*(\d{2})(?!\d)(?:\s*(AM|PM))?",
    re.IGNORECASE,
)
_CHINESE_TIME = re.compile(
    r"(?:(上午|下午|晚上|中午|早上|早晨|凌晨)\s*)?(\d{1,2}|[一二两三四五六七八九十]+)\s*(?:点|时)(?:(半)|(\d{1,2})\s*分?)?(?:\s*(AM|PM))?",
    re.IGNORECASE,
)
_PRIORITY = re.compile(r"(?<![\w])!(高|中|低|p[123])(?![\w])", re.IGNORECASE)
_TAG = re.compile(r"(?<![\w])#([\w\u4e00-\u9fff-]{1,32})")
_PROJECT = re.compile(r"(?<![\w])@([\w\u4e00-\u9fff-]{1,60})")
_ADVANCE = re.compile(r"提前\s*(半小时|半(?:个)?小时|(\d{1,3})\s*分钟|(\d{1,2})\s*(?:个)?小时)")


@dataclass
class ParsedQuickAdd:
    title: str
    due_date: date | None = None
    due_time: time | None = None
    reminder_time: time | None = None
    priority: str = "none"
    tag_names: list[str] = field(default_factory=list)
    project_name: str | None = None

    @property
    def confirmation(self) -> str:
        parts = [self.title]
        if self.due_date:
            parts.append(self.due_date.isoformat())
        if self.due_time:
            parts.append(self.due_time.strftime("%H:%M"))
        if self.priority != "none":
            parts.append(f"{self.priority} priority")
        if self.project_name:
            parts.append(f"@{self.project_name}")
        if self.tag_names:
            parts.extend(f"#{name}" for name in self.tag_names)
        return " ".join(parts)

    def to_dict(self) -> dict:
        return {
            "title": self.title,
            "dueDate": self.due_date.isoformat() if self.due_date else None,
            "dueTime": self.due_time.strftime("%H:%M") if self.due_time else None,
            "reminderTime": self.reminder_time.strftime("%H:%M") if self.reminder_time else None,
            "priority": self.priority,
            "tagNames": self.tag_names,
            "projectName": self.project_name,
        }

    def to_task_create(self, project_id: str = "inbox") -> TaskCreate:
        times = [self.reminder_time.strftime("%H:%M")] if self.reminder_time else []
        return TaskCreate(
            title=self.title,
            projectId=project_id,
            priority=self.priority,
            dueDate=self.due_date.isoformat() if self.due_date else None,
            dueTime=self.due_time.strftime("%H:%M") if self.due_time else None,
            allDay=self.due_time is None,
            reminderTimes=times,
            tagNames=self.tag_names,
            source="agent",
        )


def parse_quick_add(text: str, timezone_name: str = "Asia/Shanghai", now: datetime | None = None) -> ParsedQuickAdd:
    tz = ZoneInfo(timezone_name)
    local_now = (now or datetime.now(tz)).astimezone(tz)
    today = local_now.date()
    working = text
    ranges: list[tuple[int, int]] = []

    priority = "none"
    priority_match = _PRIORITY.search(working)
    if priority_match:
        ranges.append(priority_match.span())
        priority = {
            "高": "high",
            "p1": "high",
            "中": "medium",
            "p2": "medium",
            "低": "low",
            "p3": "low",
        }[priority_match.group(1).lower()]

    tag_names: list[str] = []
    for match in _TAG.finditer(working):
        ranges.append(match.span())
        name = match.group(1).strip()
        if name and name.casefold() not in {item.casefold() for item in tag_names}:
            tag_names.append(name)

    project_name: str | None = None
    project_match = _PROJECT.search(working)
    if project_match:
        ranges.append(project_match.span())
        project_name = project_match.group(1).strip() or None

    working = _remove_ranges(working, ranges)
    matched_date, date_span, period_hint = _find_date(working, today)
    if date_span:
        working = _remove_ranges(working, [date_span])

    matched_time, time_span, time_period_hint, is_clock = _find_time(working)
    if matched_time:
        working = _remove_ranges(working, [time_span])
    resolved_time = _resolve_time(matched_time, time_period_hint or period_hint, is_clock)

    advance_span = None
    advance_minutes = 0
    if resolved_time:
        advance = _ADVANCE.search(working)
        if advance:
            advance_span = advance.span()
            if advance.group(2):
                advance_minutes = int(advance.group(2))
            elif advance.group(3):
                advance_minutes = int(advance.group(3)) * 60
            else:
                advance_minutes = 30
            working = _remove_ranges(working, [advance_span])

    title = re.sub(r"^[\s,，、;；:：]+|[\s,，、;；:：]+$", "", working)
    title = re.sub(r"\s{2,}", " ", title).strip()
    reminder_time = None
    if resolved_time:
        minute_of_day = resolved_time.hour * 60 + resolved_time.minute - advance_minutes
        minute_of_day = max(0, minute_of_day % (24 * 60))
        reminder_time = time(hour=minute_of_day // 60, minute=minute_of_day % 60)

    return ParsedQuickAdd(
        title=title,
        due_date=matched_date,
        due_time=resolved_time,
        reminder_time=reminder_time,
        priority=priority,
        tag_names=tag_names,
        project_name=project_name,
    )


def _find_date(text: str, today: date) -> tuple[date | None, tuple[int, int] | None, str | None]:
    candidates: list[tuple[int, date, str | None]] = []
    if match := _ISO_DATE.search(text):
        try:
            value = date(int(match.group(1)), int(match.group(2)), int(match.group(3)))
            candidates.append((match.start(), value, None))
        except ValueError:
            pass
    if match := _CHINESE_DATE.search(text):
        try:
            explicit_year = int(match.group(1)) if match.group(1) else None
            value = date(explicit_year or today.year, int(match.group(2)), int(match.group(3)))
            if explicit_year is None and value < today - timedelta(days=31):
                value = value.replace(year=value.year + 1)
            candidates.append((match.start(), value, None))
        except ValueError:
            pass
    if match := _NEXT_MONTH_DATE.search(text):
        month = (today.replace(day=1) + timedelta(days=32)).replace(day=1)
        day = min(int(match.group(1)), _days_in_month(month.year, month.month))
        candidates.append((match.start(), month.replace(day=day), None))
    if match := _MONTH_END.search(text):
        if match.group(0).startswith("下"):
            first_next = (today.replace(day=1) + timedelta(days=32)).replace(day=1)
            value = first_next.replace(day=_days_in_month(first_next.year, first_next.month))
        else:
            value = today.replace(day=_days_in_month(today.year, today.month))
        candidates.append((match.start(), value, None))
    if match := _RELATIVE_DATE.search(text):
        offset = {"今天": 0, "今晚": 0, "明天": 1, "明早": 1, "后天": 2, "大后天": 3}[match.group(0)]
        hint = {"今晚": "晚上", "明早": "早上"}.get(match.group(0))
        candidates.append((match.start(), today + timedelta(days=offset), hint))
    if match := _RELATIVE_DAYS.search(text):
        candidates.append((match.start(), today + timedelta(days=int(match.group(1))), None))
    if match := _WEEKDAY.search(text):
        weekday = {"一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "日": 7, "天": 7}[match.group(2)]
        monday = today - timedelta(days=today.weekday())
        value = monday + timedelta(days=weekday - 1)
        prefix = match.group(1)
        if prefix == "下":
            value += timedelta(days=7)
        elif prefix == "下下":
            value += timedelta(days=14)
        elif prefix not in ("本", "这") and value < today:
            value += timedelta(days=7)
        candidates.append((match.start(), value, None))
    if match := _WEEKEND.search(text):
        value = today + timedelta(days=(6 - today.weekday()) % 7)
        if match.group(1) == "下":
            value += timedelta(days=7)
        candidates.append((match.start(), value, None))
    if not candidates:
        return None, None, None
    start, value, hint = min(candidates, key=lambda item: item[0])
    match = min(
        (
            candidate
            for candidate in [
                _ISO_DATE.search(text),
                _CHINESE_DATE.search(text),
                _NEXT_MONTH_DATE.search(text),
                _MONTH_END.search(text),
                _RELATIVE_DATE.search(text),
                _RELATIVE_DAYS.search(text),
                _WEEKDAY.search(text),
                _WEEKEND.search(text),
            ]
            if candidate is not None and candidate.start() == start
        ),
        key=lambda candidate: 0,
    )
    return value, match.span(), hint


def _find_time(text: str) -> tuple[re.Match | None, tuple[int, int] | None, str | None, bool]:
    if match := _CLOCK_TIME.search(text):
        return match, match.span(), match.group(1), True
    if match := _CHINESE_TIME.search(text):
        return match, match.span(), match.group(1), False
    return None, None, None, False


def _resolve_time(match: re.Match | None, period_hint: str | None, is_clock: bool) -> time | None:
    if match is None:
        return None
    hour = int(match.group(2)) if match.group(2).isdigit() else _chinese_number(match.group(2))
    if hour is None:
        return None
    if is_clock:
        minute = int(match.group(3))
        period = period_hint or match.group(1) or match.group(4)
    else:
        minute = 30 if match.group(3) else int(match.group(4) or 0)
        period = period_hint or match.group(1) or match.group(5)
    if not 0 <= hour <= 23 or not 0 <= minute <= 59:
        return None
    if period in ("下午", "晚上", "PM") and 1 <= hour <= 11:
        hour += 12
    if period in ("上午", "早上", "早晨", "凌晨", "AM") and hour == 12:
        hour = 0
    if period == "中午" and 1 <= hour <= 10:
        hour += 12
    return time(hour=hour, minute=minute)


def _chinese_number(value: str) -> int | None:
    digits = {
        "一": 1,
        "二": 2,
        "两": 2,
        "三": 3,
        "四": 4,
        "五": 5,
        "六": 6,
        "七": 7,
        "八": 8,
        "九": 9,
        "十": 10,
    }
    if "十" in value:
        tens, _, ones = value.partition("十")
        tens_value = 1 if not tens else digits.get(tens)
        ones_value = 0 if not ones else digits.get(ones)
        if tens_value is None or ones_value is None:
            return None
        return tens_value * 10 + ones_value
    return digits.get(value)


def _remove_ranges(text: str, ranges: list[tuple[int, int]]) -> str:
    for start, end in sorted(ranges, key=lambda item: item[0], reverse=True):
        if 0 <= start < end <= len(text):
            text = text[:start] + text[end:]
    return text


def _days_in_month(year: int, month: int) -> int:
    if month == 12:
        next_month = date(year + 1, 1, 1)
    else:
        next_month = date(year, month + 1, 1)
    return (next_month - timedelta(days=1)).day

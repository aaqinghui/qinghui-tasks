String isoDate(DateTime value) {
  final local = value.toLocal();
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

DateTime? parseIsoDate(String? value, {String? timezone}) {
  if (value == null || value.trim().isEmpty) return null;
  final parts = value.split('-');
  if (parts.length != 3) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return null;
  return DateTime(year, month, day);
}

DateTime dateOnly(DateTime value) {
  final local = value.toLocal();
  return DateTime(local.year, local.month, local.day);
}

DateTime addCalendarDays(DateTime value, int days) {
  final local = value.toLocal();
  return DateTime(
    local.year,
    local.month,
    local.day + days,
    local.hour,
    local.minute,
    local.second,
    local.millisecond,
    local.microsecond,
  );
}

String formatWallTime(int minutes) {
  final hour = minutes ~/ 60;
  final minute = minutes % 60;
  return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

String taskDateLabel(DateTime date, DateTime today) {
  final normalizedToday = dateOnly(today);
  final normalized = dateOnly(date);
  final delta = DateTime.utc(normalized.year, normalized.month, normalized.day)
      .difference(
        DateTime.utc(
          normalizedToday.year,
          normalizedToday.month,
          normalizedToday.day,
        ),
      )
      .inDays;
  if (delta == 0) return '今天';
  if (delta == 1) return '明天';
  if (delta == 2) return '后天';
  if (delta == -1) return '昨天';
  if (delta > 2 && delta < 7) {
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return weekdays[normalized.weekday - 1];
  }
  if (normalized.year == normalizedToday.year) {
    return '${normalized.month}月${normalized.day}日';
  }
  return '${normalized.year}年${normalized.month}月${normalized.day}日';
}

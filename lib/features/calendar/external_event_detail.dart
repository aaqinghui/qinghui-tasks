// Read-only external calendar event details shared by every calendar entry.
// Source names and links are display-only; writes never enter task storage.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'calendar_copy_guard.dart';
import '../../domain/models/task_draft.dart';
import '../tasks/task_editor_sheet.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/external_event.dart';
import '../../domain/services/external_url.dart';
import '../../domain/services/local_date.dart';
import '../../platform/native_surfaces.dart';

/// Opens the unified read-only detail dialog for [event].
Future<void> showExternalEventDetail(
  BuildContext context,
  ExternalEvent event,
) async {
  ProviderContainer? container;
  try {
    container = ProviderScope.containerOf(context, listen: false);
  } on StateError {
    container = null;
  }
  final guard = container == null ? null : CalendarCopyGuard(container, event);
  final saved = guard?.saved;
  final copy = await showDialog<bool>(
    context: context,
    builder: (_) {
      final details = ExternalEventDetailDialog(
        event: event,
        hasCopy: saved != null,
      );
      return guard?.protect(details) ?? details;
    },
  );
  if (copy != true ||
      !context.mounted ||
      guard == null ||
      !await guard.verify() ||
      !context.mounted) {
    return;
  }
  if (saved != null) {
    if (guard.saved != null) await showTaskEntry(context, guard.saved!);
    return;
  }
  var include = false;
  final choice = await showDialog<bool>(
    context: context,
    builder: (ctx) => guard.protect(
      StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('复制为任务'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(guard.destination),
              if (event.location.isNotEmpty || event.description.isNotEmpty)
                CheckboxListTile(
                  title: const Text('带入地点和说明'),
                  value: include,
                  onChanged: (v) => update(() => include = v == true),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认复制'),
            ),
          ],
        ),
      ),
    ),
  );
  if (choice != true ||
      !context.mounted ||
      !await guard.verify() ||
      !context.mounted) {
    return;
  }
  await showTaskEditor(
    context,
    null,
    reviewActive: guard.current,
    authorizeCopy: guard.verify,
    onCopied: guard.remember,
    protectCopy: guard.protect,
    initialDraft: TaskDraft(
      title: event.title,
      note: include
          ? [
              event.location,
              event.description,
            ].where((s) => s.isNotEmpty).join('\n')
          : '',
      dueDate: event.startDate,
      dueTimeMinutes: event.startTimeMinutes,
      endDate: _realEndDay(event),
      endTimeMinutes: event.endTimeMinutes,
      scheduleReminderEnabled: false,
    ),
  );
}

/// Read-only external event detail that mirrors the Android dialog.
class ExternalEventDetailDialog extends StatelessWidget {
  const ExternalEventDetailDialog({
    super.key,
    required this.event,
    this.hasCopy = false,
  });
  final bool hasCopy;

  final ExternalEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(event.color, fallback: palette.violet);
    final source = event.sourceName.trim().isEmpty
        ? event.calendarName
        : event.sourceName.trim();
    final sourceUrl = normalizeExternalUrl(event.url);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            event.title.trim().isEmpty ? '未命名日程' : event.title.trim(),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: QhSpacing.xxs),
          Text(
            '外部日历 · 只读',
            style: theme.textTheme.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _formatRange(event),
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            if (event.location.isNotEmpty) ...[
              const SizedBox(height: QhSpacing.sm),
              Text(
                event.location,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.mutedStrong,
                ),
              ),
            ],
            if (event.description.isNotEmpty) ...[
              const SizedBox(height: QhSpacing.sm),
              Text(event.description, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: QhSpacing.sm),
            Text(
              '来源：$source',
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.mutedStrong,
              ),
            ),
            const SizedBox(height: QhSpacing.sm),
            Text(
              '复制后可单独编辑任务，原日程保持不变。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: palette.mutedStrong,
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (event.allDay || event.startUtc != null && event.endUtc != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(hasCopy ? '打开已复制任务' : '复制为任务'),
          )
        else
          const Text('无法确认时区或起止时刻，请更新来源后再复制'),
        if (sourceUrl != null)
          TextButton(
            onPressed: () => _openSource(context, sourceUrl),
            child: const Text('打开来源'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }

  static Future<void> _openSource(BuildContext context, String url) async {
    final opened = await launchExternalUrl(url);
    if (opened || !context.mounted) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text('无法打开来源，已复制链接')));
  }
}

DateTime _realEndDay(ExternalEvent event) {
  final midnight =
      !event.allDay &&
      event.endTimeMinutes == 0 &&
      ((event.startUtc != null && event.endUtc != null)
          ? event.endUtc!.isAfter(event.startUtc!)
          : false);
  return midnight ? addCalendarDays(event.endDate, 1) : event.endDate;
}

String _formatRange(ExternalEvent event) {
  final start = event.allDay || event.startTimeMinutes == null
      ? isoDate(event.startDate)
      : '${isoDate(event.startDate)} ${formatWallTime(event.startTimeMinutes!)}';
  final hasEndTime = !event.allDay && event.endTimeMinutes != null;
  final differentDay = isoDate(_realEndDay(event)) != isoDate(event.startDate);
  if (!differentDay && !hasEndTime) {
    return event.allDay ? '$start · 全天' : start;
  }
  var end = differentDay ? isoDate(_realEndDay(event)) : '';
  if (hasEndTime) {
    end = end.isEmpty
        ? formatWallTime(event.endTimeMinutes!)
        : '$end ${formatWallTime(event.endTimeMinutes!)}';
  }
  return '$start 至 $end';
}

// Read-only external calendar event details shared by every calendar entry.
// Source names and links are display-only; writes never enter task storage.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';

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
) {
  return showDialog<void>(
    context: context,
    builder: (_) => ExternalEventDetailDialog(event: event),
  );
}

/// Read-only external event detail that mirrors the Android dialog.
class ExternalEventDetailDialog extends StatelessWidget {
  const ExternalEventDetailDialog({super.key, required this.event});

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
              '外部日程不能在此完成、编辑或设置提醒；如需处理，可复制标题后新建任务。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: palette.mutedStrong,
              ),
            ),
          ],
        ),
      ),
      actions: [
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

String _formatRange(ExternalEvent event) {
  final start = event.allDay || event.startTimeMinutes == null
      ? isoDate(event.startDate)
      : '${isoDate(event.startDate)} ${formatWallTime(event.startTimeMinutes!)}';
  final hasEndTime = !event.allDay && event.endTimeMinutes != null;
  final differentDay = isoDate(event.endDate) != isoDate(event.startDate);
  if (!differentDay && !hasEndTime) {
    return event.allDay ? '$start · 全天' : start;
  }
  var end = differentDay ? isoDate(event.endDate) : '';
  if (hasEndTime) {
    end = end.isEmpty
        ? formatWallTime(event.endTimeMinutes!)
        : '$end ${formatWallTime(event.endTimeMinutes!)}';
  }
  return '$start 至 $end';
}

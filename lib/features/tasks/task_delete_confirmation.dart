// Shared task and repeating-series deletion confirmation dialog.
// Keeps archive, task list and calendar surfaces on one appearance scope and copy.
import 'package:qinghui_tasks/design/material.dart';

import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';

/// Confirms deletion, including repeating-series wording, before callers move
/// the task to trash. Preserves the originating page's appearance overlay.
Future<bool> confirmTaskDeletion(BuildContext context, Task task) async {
  final pageContext = context;
  final repeatingSeries = task.occurrenceDate != null || task.repeats;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => qhAppearanceOverlay(
      pageContext,
      Builder(
        builder: (context) => AlertDialog(
          title: Text(repeatingSeries ? '删除重复系列？' : '删除任务？'),
          content: Text(
            repeatingSeries
                ? '这会删除「${task.title}」的整个重复系列，其他日期也不会再出现。'
                : '删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。',
          ),
          actions: qhDialogActions(context, [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: QhPalette.of(context).highRed,
              ),
              child: const Text('删除'),
            ),
          ]),
        ),
      ),
    ),
  );
  return confirmed == true;
}

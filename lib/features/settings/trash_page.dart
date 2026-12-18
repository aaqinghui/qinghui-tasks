import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';

class TrashPage extends ConsumerWidget {
  const TrashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(taskControllerProvider);
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: Text(
          '最近删除${store.trash.isEmpty ? '' : ' ${store.trash.length}'}',
        ),
      ),
      body: store.trash.isEmpty
          ? const QhEmptyState(
              icon: Symbols.delete_sweep_rounded,
              title: '最近删除是空的',
              message: '删除的任务会先放在这里，可以在这里恢复。',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.sm,
                QhSpacing.md,
                QhSpacing.xxl,
              ),
              itemCount: store.trash.length,
              separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.xs),
              itemBuilder: (context, index) {
                final task = store.trash[index];
                return Material(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(QhRadii.md),
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(
                      QhSpacing.md,
                      QhSpacing.xs,
                      QhSpacing.xs,
                      QhSpacing.xs,
                    ),
                    title: Text(task.title),
                    subtitle: Text(_deletedLabel(task)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '恢复任务',
                          onPressed: () {
                            ref
                                .read(taskControllerProvider.notifier)
                                .restoreFromTrash(task.id);
                            showQhMessage(
                              ScaffoldMessenger.of(context),
                              '已恢复“${task.title}”',
                            );
                          },
                          icon: const Icon(Symbols.restore_rounded),
                        ),
                        IconButton(
                          tooltip: '彻底删除',
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('彻底删除任务？'),
                                content: Text('“${task.title}”将从最近删除中隐藏。'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                    child: const Text('取消'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(true),
                                    child: const Text('彻底删除'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true) {
                              ref
                                  .read(taskControllerProvider.notifier)
                                  .purgeFromTrash(task.id);
                            }
                          },
                          icon: Icon(
                            Symbols.delete_forever_rounded,
                            color: palette.highRed,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  String _deletedLabel(Task task) {
    final value = task.deletedAt?.toLocal();
    if (value == null) return '已删除';
    return '${value.month}月${value.day}日删除';
  }
}

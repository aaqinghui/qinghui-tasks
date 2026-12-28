// The prefilled reference is separate from typed or parsed labels so an
// expired tag can never be silently recreated in another list.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/desktop_input.dart';
import '../../application/task_controller.dart';
import '../../application/desktop_controller.dart';
import '../../domain/models/task_draft.dart';
import '../../application/organizer_controller.dart';
import '../../domain/models/organizer.dart';

extension SubmitDesktopInput on DesktopInput {
  void submit(WidgetRef ref, TaskDraft draft) {
    final task = commit(
      ref.read(taskRepositoryProvider),
      draft,
      ref.read(desktopControllerProvider.notifier).scope,
    );
    ref.read(taskControllerProvider.notifier).refresh();
    ref.read(organizerControllerProvider.notifier).refresh();
    onSaved?.call(task);
  }
}

class DesktopTagChip extends ConsumerWidget {
  const DesktopTagChip({
    super.key,
    required this.input,
    required this.projectId,
    required this.onChanged,
  });
  final DesktopInput input;
  final String projectId;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags = ref
        .watch(organizerControllerProvider)
        .tags
        .where((t) => !t.deleted && t.projectId == projectId)
        .toList();
    final selected = tags
        .where((t) => t.id == input.tagId && t.projectId == input.tagProject)
        .firstOrNull;
    return Align(
      alignment: Alignment.centerLeft,
      child: InputChip(
        label: Text(
          selected == null ? '原标签已不可用 · 重新选择' : '#${selected.name}',
          overflow: TextOverflow.ellipsis,
        ),
        deleteButtonTooltipMessage: '去掉标签',
        onDeleted: () {
          input.chooseTag(null, projectId);
          onChanged();
        },
        onPressed: () async {
          final choice = await showModalBottomSheet<TaskTag>(
            context: context,
            useSafeArea: true,
            builder: (ctx) => ListView(
              shrinkWrap: true,
              children: [
                const ListTile(title: Text('重新选择标签')),
                if (tags.isEmpty) const ListTile(title: Text('当前清单暂无可用标签')),
                for (final tag in tags)
                  ListTile(
                    title: Text(tag.name),
                    onTap: () => Navigator.pop(ctx, tag),
                  ),
                ListTile(
                  title: const Text('取消'),
                  onTap: () => Navigator.pop(ctx),
                ),
              ],
            ),
          );
          if (choice != null && context.mounted) {
            input.chooseTag(choice.id, choice.projectId);
            onChanged();
          }
        },
      ),
    );
  }
}

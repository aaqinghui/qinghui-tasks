// Management command confirmations for archive, deletion and filter visibility cleanup.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'management_page.dart';

Future<void> _toggleArchive(
  BuildContext context,
  WidgetRef ref,
  TaskProject project,
) async {
  if (project.archived) {
    try {
      ref
          .read(taskControllerProvider.notifier)
          .updateProject(project.id, archived: false);
      if (context.mounted) {
        showQhMessage(ScaffoldMessenger.of(context), '已恢复“${project.name}”');
      }
    } on Exception catch (error) {
      if (context.mounted) {
        showQhMessage(ScaffoldMessenger.of(context), error.toString());
      }
    }
    return;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('归档清单？'),
      content: Text('“${project.name}”会从侧栏隐藏，任务仍会保留，之后可以恢复。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('归档'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    ref
        .read(taskControllerProvider.notifier)
        .updateProject(project.id, archived: true);
    if (context.mounted) {
      showQhMessage(ScaffoldMessenger.of(context), '已归档“${project.name}”');
    }
  } on Exception catch (error) {
    if (context.mounted) {
      showQhMessage(ScaffoldMessenger.of(context), error.toString());
    }
  }
}

Future<void> _confirmDeleteFolder(
  BuildContext context,
  WidgetRef ref,
  ProjectFolder folder,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除文件夹？'),
      content: Text('“${folder.name}”中的清单和子文件夹会移到上一级，任务不会被删除。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    ref.read(organizerControllerProvider.notifier).deleteFolder(folder.id);
  }
}

Future<void> _confirmDeleteFilter(
  BuildContext context,
  WidgetRef ref,
  SavedTaskFilter filter,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除筛选器？'),
      content: Text('将删除“${filter.name}”并同步删除状态，任务不会被删除。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    ref.read(organizerControllerProvider.notifier).deleteFilter(filter.id);
    ref
        .read(appPreferencesProvider.notifier)
        .setFilterVisible('custom:${filter.id}', true);
  }
}

Future<void> _confirmDeleteCategory(
  BuildContext context,
  WidgetRef ref,
  TaskCategory category,
  int usage,
) async {
  if (usage > 0) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('暂时不能删除'),
        content: Text('还有 $usage 项待完成任务使用“${category.name}”，请先调整分类。'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    return;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除分类？'),
      content: Text('将删除“${category.name}”并同步到其他设备。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    ref.read(taskControllerProvider.notifier).deleteCategory(category.id);
    ref
        .read(appPreferencesProvider.notifier)
        .setFilterVisible('category:${category.id}', true);
  } on Exception catch (error) {
    if (context.mounted) {
      showQhMessage(ScaffoldMessenger.of(context), error.toString());
    }
  }
}

Future<void> _confirmDeleteTag(
  BuildContext context,
  WidgetRef ref,
  TaskTag tag,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除标签？'),
      content: Text('将删除 #${tag.name}，任务本身不会被删除。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    ref.read(organizerControllerProvider.notifier).deleteTag(tag.id);
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';

import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/models/task_draft.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/quick_add_parser.dart';

Future<bool?> showQuickAddSheet(
  BuildContext context, {
  String initialText = '',
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    builder: (_) => QuickAddSheet(initialText: initialText),
  );
}

class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.initialText = ''});

  final String initialText;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  late final TextEditingController _controller;
  final _focusNode = FocusNode();
  QuickAddResult? _preview;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    if (widget.initialText.trim().isNotEmpty) {
      _preview = QuickAddParser.parse(
        widget.initialText,
        today: DateTime.now(),
      );
    }
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _updatePreview(String value) {
    setState(() {
      _preview = value.trim().isEmpty
          ? null
          : QuickAddParser.parse(value, today: DateTime.now());
      _error = null;
    });
  }

  void _submit() {
    final result = _preview;
    if (result == null || result.title.trim().isEmpty) return;
    final store = ref.read(taskControllerProvider);
    final project = store.projects.where(
      (item) => item.name == result.projectName,
    );
    final projectId = project.isEmpty ? 'inbox' : project.first.id;
    final reminders = <TaskReminder>[];
    if (result.reminderTimeMinutes != null) {
      reminders.add(
        TaskReminder(
          id: const Uuid().v4(),
          minuteOfDay: result.reminderTimeMinutes!,
        ),
      );
    }
    try {
      ref
          .read(taskControllerProvider.notifier)
          .createTask(
            TaskDraft(
              title: result.title,
              projectId: projectId,
              priority: result.priority ?? TaskPriority.none,
              dueDate: result.dueDate,
              dueTimeMinutes: result.dueTimeMinutes,
              labels: result.labels,
              reminders: reminders,
            ),
          );
      Navigator.of(context).pop(true);
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    return AnimatedPadding(
      duration: const Duration(milliseconds: QhMotionMs.quickMs),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: Material(
        color: palette.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: QhControl.sheetHandleWidth,
                    height: QhControl.sheetHandleHeight,
                    margin: const EdgeInsets.only(bottom: QhSpacing.xs),
                    decoration: BoxDecoration(
                      color: palette.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(child: Text('快速添加', style: textTheme.titleLarge)),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Symbols.close_rounded),
                    ),
                  ],
                ),
                TextField(
                  key: const ValueKey('quick-add-input'),
                  controller: _controller,
                  focusNode: _focusNode,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  style: textTheme.bodyLarge,
                  decoration: InputDecoration(
                    hintText: '添加任务，如：明天下午三点交周报 #工作 !高',
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清空',
                            onPressed: () {
                              _controller.clear();
                              _updatePreview('');
                            },
                            icon: const Icon(Symbols.close_rounded),
                          ),
                  ),
                  onChanged: _updatePreview,
                ),
                if (_preview != null) ...[
                  const SizedBox(height: QhSpacing.sm),
                  _Preview(preview: _preview!),
                ],
                if (_error != null) ...[
                  const SizedBox(height: QhSpacing.sm),
                  Text(
                    _error!,
                    style: textTheme.bodySmall?.copyWith(
                      color: palette.highRed,
                    ),
                  ),
                ],
                const SizedBox(height: QhSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: QhSpacing.xs),
                    FilledButton.icon(
                      key: const ValueKey('quick-add-submit'),
                      onPressed: _preview == null ? null : _submit,
                      icon: const Icon(Symbols.add_rounded, size: 18),
                      label: const Text('添加'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.preview});

  final QuickAddResult preview;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final today = DateTime.now();
    final chips = <Widget>[];
    if (preview.dueDate != null) {
      chips.add(
        _Chip(
          icon: Symbols.calendar_today_rounded,
          label: taskDateLabel(preview.dueDate!, today),
        ),
      );
    }
    if (preview.dueTimeMinutes != null) {
      chips.add(
        _Chip(
          icon: Symbols.schedule_rounded,
          label: formatWallTime(preview.dueTimeMinutes!),
        ),
      );
    }
    if (preview.priority != null && preview.priority != TaskPriority.none) {
      chips.add(
        _Chip(
          icon: Symbols.flag_rounded,
          label: '${preview.priority!.label}优先级',
          color: palette.highRed,
        ),
      );
    }
    for (final label in preview.labels) {
      chips.add(_Chip(icon: Symbols.tag_rounded, label: '#$label'));
    }
    if (preview.projectName != null) {
      chips.add(
        _Chip(icon: Symbols.inbox_rounded, label: '@${preview.projectName}'),
      );
    }
    if (preview.advanceIgnored) {
      chips.add(_Chip(icon: Symbols.info_rounded, label: '提前提醒跨天，已忽略'));
    }
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: QhSpacing.xs,
      runSpacing: QhSpacing.xs,
      children: chips,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final foreground = color ?? palette.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(QhRadii.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}

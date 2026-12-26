// Task descriptions use the same safe block widgets as assistant messages.
// Formatting and conversion are local draft edits; only the owner saves.
// History stores text and structured items together to avoid partial undo.
import 'package:flutter/rendering.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:uuid/uuid.dart';

import '../../design/generated/qh_tokens.dart';
import '../../domain/models/task.dart';
import '../../domain/services/generated/qh_control_policy.dart';
import '../../domain/services/task_markdown.dart';
import '../shared/markdown_blocks.dart';
import 'task_note_format.dart';

/// Renders a draft or saved note with the actual checklist at its placement.
class TaskNoteBody extends StatelessWidget {
  const TaskNoteBody({
    super.key,
    required this.source,
    required this.document,
    required this.checklist,
    this.onEdit,
  });
  final String source;
  final TaskMarkdown document;
  final List<Widget> checklist;
  final ValueChanged<int>? onEdit;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final block in document.blocks) {
      if (block['kind'] == 'checklist') {
        children.addAll(checklist);
        continue;
      }
      final blockStart = block['offset'] as int? ?? 0;
      final widgets = MarkdownBlocks(
        blocks: [block],
        selectable: onEdit == null,
      ).build(context);
      for (final widget in widgets) {
        if (children.isNotEmpty) {
          children.add(const SizedBox(height: QhSpacing.xs));
        }
        if (onEdit == null) {
          children.add(widget);
          continue;
        }
        var cursor = blockStart;
        children.add(
          Builder(
            builder: (context) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onEdit!(cursor),
              onTapDown: (tap) {
                final render = context.findRenderObject();
                cursor = blockStart;
                void locate(RenderObject child) {
                  if (child is RenderParagraph) {
                    final local = child.globalToLocal(tap.globalPosition);
                    if (!(Offset.zero & child.size).contains(local)) return;
                    final visible = child.text.toPlainText();
                    final hit = child.getPositionForOffset(local).offset;
                    // Walk displayed glyphs in order, skipping syntax in the source.
                    for (var i = 0; i < visible.length; i++) {
                      final match = source.indexOf(visible[i], cursor);
                      if (match < 0) break;
                      cursor = match;
                      if (i == hit) break;
                      cursor++;
                    }
                    return;
                  }
                  child.visitChildren(locate);
                }

                if (render != null) locate(render);
              },
              child: widget,
            ),
          ),
        );
      }
    }
    if (onEdit != null &&
        (children.isEmpty ||
            document.blocks.every(
              (b) =>
                  b['kind'] == 'checklist' ||
                  b['kind'] == 'code' ||
                  b['kind'] == 'hr',
            ) ||
            document.blocks.any(
              (b) =>
                  (b['inlines'] as List?)?.any(
                    (node) => node['kind'] == 'link',
                  ) ??
                  false,
            ))) {
      children.insert(
        0,
        TextButton(onPressed: () => onEdit!(0), child: const Text('编辑描述')),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

typedef _Snapshot = ({TextEditingValue value, List<TaskChecklistItem> items});

/// Keyboard tools shared by quick add, full editing and single occurrences.
class TaskNoteToolbar extends StatefulWidget {
  const TaskNoteToolbar({
    super.key,
    this.maxLength,
    required this.controller,
    required this.focus,
    required this.items,
    required this.onChange,
  });
  final int? maxLength;
  final TextEditingController controller;
  final FocusNode focus;
  final List<TaskChecklistItem> items;
  final ValueChanged<List<TaskChecklistItem>> onChange;
  @override
  State<TaskNoteToolbar> createState() => _TaskNoteToolbarState();
}

class _TaskNoteToolbarState extends State<TaskNoteToolbar> {
  final _past = <_Snapshot>[];
  final _future = <_Snapshot>[];
  _Snapshot? _last;
  _Snapshot get _now => (value: widget.controller.value, items: widget.items);
  String? _parsedText;
  TaskMarkdown? _parsed;

  void _restore(_Snapshot snapshot) {
    _last = snapshot;
    widget.controller.value = snapshot.value.copyWith(
      composing: TextRange.empty,
    );
    widget.onChange(snapshot.items);
    widget.focus.requestFocus();
  }

  void _apply(TextEditingValue? value, [List<TaskChecklistItem>? items]) {
    if (value == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请在普通段落中放置待办位置')));
      return;
    }
    if (value == widget.controller.value && items == null) return;
    if (widget.maxLength != null &&
        value.text.characters.length > widget.maxLength!) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('描述过长，请在完整编辑页继续编辑')));
      return;
    }
    if (_past.length >= 20) _past.removeAt(0);
    _past.add(_now);
    _future.clear();
    _restore((value: value, items: items ?? widget.items));
  }

  Future<void> _preview() async {
    final source = widget.controller.text;
    final document = TaskMarkdown.parse(source);
    final rows = <Widget>[
      for (final item in widget.items)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Checkbox(value: item.completed, onChanged: null),
          title: Text(item.title),
        ),
    ];
    widget.focus.unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('描述预览')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(QhSpacing.editorDocument),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (source.isNotEmpty)
                    TaskNoteBody(
                      source: source,
                      document: document,
                      checklist: rows,
                    ),
                  if (document.placement == null) ...rows,
                  if (source.isEmpty && rows.isEmpty) const Text('暂无描述'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) widget.focus.requestFocus();
  }

  Future<void> _convert(NoteConversion candidate) async {
    final before = _now;
    final rows = candidate.rows;
    final allowed =
        before.items.length + rows.length <=
        QhControlPolicy.agentMaxChecklistItems;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('转为待办清单？'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              allowed
                  ? '将以下 ${rows.length} 项移到待办清单，保留勾选状态。'
                  : '转换后超过 100 项，请先减少待办。',
            ),
            for (final row in rows)
              Text('${row.checked ? "☑" : "☐"} ${row.title}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: allowed ? () => Navigator.pop(context, true) : null,
            child: const Text('确认转换'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    widget.focus.requestFocus();
    if (accepted != true ||
        before.value.text != widget.controller.text ||
        before.items != widget.items) {
      return;
    }
    final items = [...before.items];
    for (final row in rows) {
      items.add(
        TaskChecklistItem(
          id: const Uuid().v4(),
          title: row.title,
          completed: row.checked,
          sortOrder: items.length,
        ),
      );
    }
    _apply(convertNoteList(before.value.text, candidate), items);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.focus, widget.controller]),
      builder: (context, _) {
        if (!widget.focus.hasFocus) return const SizedBox.shrink();
        final value = widget.controller.value;
        // Manual edits start a new history so undo cannot erase later typing.
        if (_last != null &&
            (_last!.value.text != value.text || _last!.items != widget.items)) {
          _past.clear();
          _future.clear();
          _last = null;
        }
        if (_parsedText != value.text) {
          _parsedText = value.text;
          _parsed = value.text.contains('[')
              ? TaskMarkdown.parse(value.text)
              : null;
        }
        final candidates = _parsed?.conversions ?? const <NoteConversion>[];
        final cursor = value.selection.extentOffset;
        final active =
            candidates
                .where((c) => cursor >= c.range.start && cursor <= c.range.end)
                .firstOrNull ??
            (candidates.length == 1 ? candidates.firstOrNull : null);
        return TextFieldTapRegion(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                TextButton(onPressed: _preview, child: const Text('预览')),
                if (_past.isNotEmpty)
                  IconButton(
                    tooltip: '撤销格式或转换',
                    onPressed: () {
                      _future.add(_now);
                      _restore(_past.removeLast());
                    },
                    icon: const Icon(Icons.undo),
                  ),
                if (_future.isNotEmpty)
                  IconButton(
                    tooltip: '重做格式或转换',
                    onPressed: () {
                      _past.add(_now);
                      _restore(_future.removeLast());
                    },
                    icon: const Icon(Icons.redo),
                  ),
                if (active != null)
                  TextButton(
                    key: const ValueKey('markdown-convert'),
                    onPressed: () => _convert(active),
                    child: Text('转为待办清单（${active.rows.length} 项）'),
                  ),
                for (final format in NoteFormat.values)
                  TextButton(
                    onPressed: () =>
                        _apply(formatNote(widget.controller.value, format)),
                    child: Text(format.label),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

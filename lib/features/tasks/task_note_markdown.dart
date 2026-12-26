import 'package:flutter/rendering.dart';
import 'package:qinghui_tasks/design/material.dart';

import '../../design/generated/qh_tokens.dart';
import '../../domain/services/task_markdown.dart';
import '../shared/markdown_blocks.dart';

/// Renders the saved note. Tap a block to edit its Markdown source.
class TaskNoteBody extends StatelessWidget {
  const TaskNoteBody({
    super.key,
    required this.source,
    required this.document,
    required this.checklist,
    required this.onEdit,
  });
  final String source;
  final TaskMarkdown document;
  final List<Widget> checklist;
  final ValueChanged<int> onEdit;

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
        selectable: false,
        selectableCode: false,
      ).build(context);
      for (final widget in widgets) {
        if (children.isNotEmpty) {
          children.add(const SizedBox(height: QhSpacing.xs));
        }
        var cursor = blockStart;
        children.add(
          Builder(
            builder: (context) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onEdit(cursor),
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
    // Blank space and checklist titles also open the source. Child gestures
    // still own links, copy actions and checkbox toggles.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onEdit(document.placement?.start ?? 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

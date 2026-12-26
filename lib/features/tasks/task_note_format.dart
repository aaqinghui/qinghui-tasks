// Source edits for task descriptions. Flutter selections use UTF-16 offsets.
// Change only the selected ranges and retain surrounding whitespace and
// line endings so preview, undo and sync all refer to the same source.
import 'package:flutter/services.dart';

import '../../domain/services/task_markdown.dart';

/// A formatting operation that can be applied to a draft selection.
enum NoteFormat {
  bold('粗体', '**'),
  italic('斜体', '*'),
  strike('删除线', '~~'),
  heading('标题', '## '),
  bullet('无序列表', '- '),
  number('有序列表', '1. '),
  quote('引用', '> '),
  code('行内代码', '`'),
  fence('代码块', '```'),
  link('链接', '['),
  placement('待办位置', '{{checklist}}');

  const NoteFormat(this.label, this.token);
  final String label;
  final String token;
}

String _newline(String text) =>
    RegExp(r'\r\n?|\n').firstMatch(text)?[0] ?? '\n';

TextEditingValue _replace(
  String text,
  int start,
  int end,
  String value, {
  int? anchor,
  int? extent,
}) {
  return TextEditingValue(
    text: text.replaceRange(start, end, value),
    selection: TextSelection(
      baseOffset: anchor ?? start + value.length,
      extentOffset: extent ?? anchor ?? start + value.length,
    ),
  );
}

TextEditingValue _standalone(String source, int start, int end, String body) {
  final nl = _newline(source);
  final left = source.substring(0, start);
  final right = source.substring(end);
  // Count existing boundaries independently of the preferred insertion EOL.
  // A single CRLF must not backtrack into two separate line endings.
  const eol = r'(?:\r\n|\r(?!\n)|(?<!\r)\n)';
  final prefix = left.isEmpty || RegExp('$eol[ \\t]*$eol\$').hasMatch(left)
      ? ''
      : (left.endsWith('\r') || left.endsWith('\n'))
      ? nl
      : '$nl$nl';
  final suffix = right.isEmpty || RegExp('^$eol[ \\t]*$eol').hasMatch(right)
      ? ''
      : right.startsWith(RegExp(r'[\r\n]'))
      ? nl
      : '$nl$nl';
  return _replace(
    source,
    start,
    end,
    '$prefix$body$suffix',
    anchor: start + prefix.length + body.length,
  );
}

/// Returns null when a marker would land inside code or another non-paragraph block.
TextEditingValue? formatNote(TextEditingValue value, NoteFormat action) {
  final text = value.text;
  final range = value.selection;
  final start = range.isValid ? range.start : text.length;
  final end = range.isValid ? range.end : text.length;
  final selected = text.substring(start, end);
  final token = action.token;
  final nl = _newline(text);
  switch (action) {
    case NoteFormat.placement:
      final previous = TaskMarkdown.parse(text).placement;
      var source = text;
      var target = start;
      if (previous != null) {
        if (start >= previous.start && start <= previous.end) return value;
        source = source.replaceRange(previous.start, previous.end, '');
        if (start > previous.end) target -= previous.end - previous.start;
      }
      final next = _standalone(source, target, target, token);
      final placed = TaskMarkdown.parse(next.text).placement;
      if (placed == null || placed.end != next.selection.end) return null;
      return next;
    case NoteFormat.heading:
    case NoteFormat.number:
    case NoteFormat.bullet:
    case NoteFormat.quote:
      final from = text.substring(0, start).lastIndexOf(RegExp(r'[\r\n]')) + 1;
      final part = text.substring(from, end);
      var number = 1;
      final formatted =
          token +
          part.replaceAllMapped(RegExp(r'\r\n?|\n'), (m) {
            if (m.end == part.length) return m[0]!;
            return m[0]! +
                (action == NoteFormat.number ? '${++number}. ' : token);
          });
      return _replace(
        text,
        from,
        end,
        formatted,
        anchor: start + token.length,
        extent: from + formatted.length,
      );
    case NoteFormat.fence:
      final fence = selected.contains(token) ? '~~~' : token;
      final next = _standalone(text, start, end, '$fence$nl$selected$nl$fence');
      final last = next.selection.end - fence.length - nl.length;
      return next.copyWith(
        selection: TextSelection(
          baseOffset: last - selected.length,
          extentOffset: last,
        ),
      );
    case NoteFormat.link:
      final label = selected.isEmpty ? '链接文字' : selected;
      final anchor = start + label.length + 3;
      return _replace(
        text,
        start,
        end,
        '[$label](https://)',
        anchor: anchor,
        extent: anchor + 8,
      );
    default:
      return _replace(
        text,
        start,
        end,
        '$token$selected$token',
        anchor: start + token.length,
        extent: end + token.length,
      );
  }
}

/// Replaces only the confirmed list. Never overwrite a different checklist position.
TextEditingValue? convertNoteList(String source, NoteConversion candidate) {
  final range = candidate.range;
  final old = TaskMarkdown.parse(source).placement;
  final next = old == null
      ? _standalone(source, range.start, range.end, TaskMarkdown.marker)
      : _replace(source, range.start, range.end, '');
  return TaskMarkdown.parse(next.text).placement == null ? null : next;
}

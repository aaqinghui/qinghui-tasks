// Offline Markdown for task notes. Only display nodes leave the parser.
// Keep UTF-16 source positions separate from text rendered by the UI.
// A checklist placement is meaningful only in a top-level literal paragraph.

import 'package:markdown/markdown.dart' as md;

import 'external_url.dart';
import 'generated/qh_control_policy.dart';

typedef _Block = Map<String, dynamic>;

/// A source span excluding its final newline, suitable for an atomic edit.
typedef NoteRange = ({int start, int end});

/// A complete flat Markdown checklist, never a partial nested list.
typedef NoteConversion = ({
  NoteRange range,
  List<({String title, bool checked})> rows,
});

/// Rendering and search projections. The original note remains authoritative.
class TaskMarkdown {
  const TaskMarkdown._(
    this.blocks,
    this.visible,
    this.placement,
    this.conversions,
  );
  final List<Map<String, dynamic>> blocks;
  final String visible;
  final NoteRange? placement;
  final List<NoteConversion> conversions;
  static const marker = '{{checklist}}';

  static TaskMarkdown parse(String source) {
    TaskMarkdown plain() => TaskMarkdown._(
      [
        {
          'kind': 'paragraph',
          'inlines': [
            {'kind': 'text', 'text': source},
          ],
        },
      ],
      source,
      null,
      const [],
    );
    if (source.length > 65536 || source.isEmpty) return plain();
    try {
      return _NoteParser(source).parse();
    } on Object {
      // Malformed or pathologically nested notes must still be editable.
      return plain();
    }
  }
}

// Store small plain projections only. No widget or task state is cached.
final _visible = <String, String>{};

/// Search the same visible labels as the reader, excluding link destinations.
String taskNoteText(String source) {
  if (source.isEmpty || source.length > 65536) return source;
  final hit = _visible.remove(source);
  final text = hit ?? TaskMarkdown.parse(source).visible;
  if (source.length <= 4096) {
    if (_visible.length >= 192) _visible.remove(_visible.keys.first);
    _visible[source] = text;
  }
  return text;
}

/// Compact note preview without formatting syntax or placement controls.
String taskNoteSummary(String source) =>
    taskNoteText(source).replaceAll(RegExp(r'\s+'), ' ').trim();

class _NoteParser {
  _NoteParser(this.source);
  final String source;
  final positions = Map<md.Line, int>.identity();
  final ranges = Map<md.Node, NoteRange>.identity();
  final candidates = <NoteConversion>[];
  NoteRange? marker;
  int budget = 4096;

  TaskMarkdown parse() {
    final lines = <md.Line>[];
    var cursor = 0;
    for (final match in RegExp(r'\r\n?|\n|$').allMatches(source)) {
      final line = md.Line(source.substring(cursor, match.start));
      positions[line] = cursor;
      lines.add(line);
      cursor = match.end;
    }
    final document = md.Document(
      encodeHtml: false,
      extensionSet: md.ExtensionSet.none,
      withDefaultBlockSyntaxes: false,
      blockSyntaxes: [
        const md.EmptyBlockSyntax(),
        const md.FencedCodeBlockSyntax(),
        const md.TableSyntax(),
        const md.SetextHeaderSyntax(),
        const md.HeaderSyntax(),
        const md.CodeBlockSyntax(),
        const md.BlockquoteSyntax(),
        const md.HorizontalRuleSyntax(),
        _SourceList(this),
        const md.OrderedListSyntax(),
        const md.LinkReferenceDefinitionSyntax(),
        _SourceParagraph(this),
      ],
      inlineSyntaxes: [md.StrikethroughSyntax(), md.AutolinkExtensionSyntax()],
    );
    final nodes = document.parseLineList(lines);
    final blocks = <_Block>[];
    final visible = <String>[];
    var searchFrom = 0;
    for (final node in nodes) {
      final span = ranges[node];
      if (span != null && node is md.Element) {
        final raw = source.substring(span.start, span.end);
        if (node.tag == 'p' &&
            marker == null &&
            raw.trim() == TaskMarkdown.marker) {
          marker = span;
          searchFrom = span.end;
          blocks.add({'kind': 'checklist'});
          continue;
        }
        if (node.tag == 'ul') _candidate(raw, span, node.children!.length);
      }
      final block = _block(node, 0);
      final text = _text(node);
      final firstWord = text.trim().split(RegExp(r'\s+')).first;
      final found = firstWord.isEmpty
          ? -1
          : source.indexOf(firstWord, searchFrom);
      final offset = span?.start ?? (found >= 0 ? found : searchFrom);
      block['offset'] = offset;
      searchFrom =
          span?.end ?? (offset + firstWord.length).clamp(0, source.length);
      blocks.add(block);
      visible.add(text);
    }
    if (blocks.isEmpty) throw const FormatException();
    return TaskMarkdown._(blocks, visible.join('\n'), marker, candidates);
  }

  void record(md.Line first, md.BlockParser parser, md.Node? node) {
    final start = positions[first];
    if (node == null || start == null) return;
    final next = parser.isDone ? source.length : positions[parser.current];
    if (next == null || next <= start) return;
    var end = next;
    while (end > start &&
        (source[end - 1] == '\n' || source[end - 1] == '\r')) {
      end--;
    }
    ranges[node] = (start: start, end: end);
  }

  void _candidate(String raw, NoteRange range, int topLevelCount) {
    final rows = <({String title, bool checked})>[];
    final row = RegExp(r'^ {0,3}[-+*][ \t]+\[([ xX])\][ \t]+(.+)$');
    for (final line in raw.split(RegExp(r'\r\n?|\n'))) {
      final match = row.firstMatch(line);
      if (match == null) return;
      final title = match[2]!.trim();
      if (title.isEmpty ||
          title.length > QhControlPolicy.agentMaxChecklistTitle ||
          rows.length >= QhControlPolicy.agentMaxChecklistItems) {
        return;
      }
      rows.add((title: title, checked: match[1] != ' '));
    }
    // Indented lines can look like bullets but belong to a parent item.
    if (rows.isNotEmpty && rows.length == topLevelCount) {
      candidates.add((range: range, rows: rows));
    }
  }

  String _text(md.Node node) {
    if (node is! md.Element) return node.textContent;
    if (node.tag == 'br') return '\n';
    if (node.tag == 'img') return node.attributes['alt'] ?? '';
    final separator = switch (node.tag) {
      'ul' || 'ol' || 'blockquote' || 'table' || 'thead' || 'tbody' => '\n',
      'tr' => ' ',
      _ => '',
    };
    return (node.children ?? []).map(_text).join(separator);
  }

  void _check(int depth) {
    if (--budget < 0 || depth > 32) throw const FormatException();
  }

  _Block _block(md.Node node, int depth) {
    _check(depth);
    final element = node is md.Element ? node : null;
    final children = element?.children ?? <md.Node>[];
    final tag = element?.tag ?? '';
    if (RegExp(r'^h[1-6]$').hasMatch(tag)) {
      return {
        'kind': 'heading',
        'level': int.parse(tag[1]),
        'inlines': _inline(children, depth + 1),
      };
    }
    switch (tag) {
      case 'hr':
        return {'kind': 'hr'};
      case 'pre':
        return {'kind': 'code', 'text': node.textContent};
      case 'blockquote':
        return {
          'kind': 'quote',
          'blocks': [for (final n in children) _block(n, depth + 1)],
        };
      case 'ol':
      case 'ul':
        return {
          'kind': 'list',
          'ordered': tag == 'ol',
          'start': int.tryParse(element!.attributes['start'] ?? '') ?? 1,
          'items': [
            for (final item in children.whereType<md.Element>())
              {'blocks': _item(item.children ?? [], depth + 1)},
          ],
        };
      case 'table':
        final table = <String, dynamic>{'kind': 'table'};
        for (final section in children.whereType<md.Element>()) {
          table[section.tag == 'thead' ? 'header' : 'rows'] = [
            for (final row in section.children!.whereType<md.Element>())
              [
                for (final cell in row.children!.whereType<md.Element>())
                  _inline(cell.children ?? [], depth + 1),
              ],
          ];
        }
        return table;
      default:
        return {
          'kind': 'paragraph',
          'inlines': _inline(element == null ? [node] : children, depth + 1),
        };
    }
  }

  List<_Block> _item(List<md.Node> nodes, int depth) {
    final blocks = <_Block>[];
    final run = <md.Node>[];
    void flush() {
      if (run.isEmpty) return;
      blocks.add({'kind': 'paragraph', 'inlines': _inline(run, depth + 1)});
      run.clear();
    }

    for (final node in nodes) {
      if (node is md.Element &&
          const {
            'p',
            'ol',
            'ul',
            'blockquote',
            'pre',
            'table',
            'hr',
          }.contains(node.tag)) {
        flush();
        blocks.add(_block(node, depth + 1));
      } else {
        run.add(node);
      }
    }
    flush();
    return blocks;
  }

  List<_Block> _inline(List<md.Node> nodes, int depth) {
    final result = <_Block>[];
    for (final node in nodes) {
      _check(depth);
      if (node is md.Element) {
        final tag = node.tag;
        if (tag == 'br') {
          result.add({'kind': 'break'});
          continue;
        }
        if (tag == 'code') {
          result.add({'kind': 'code', 'text': node.textContent});
          continue;
        }
        if (const {'strong', 'em', 'del', 'a'}.contains(tag)) {
          final children = _inline(node.children ?? [], depth + 1);
          if (tag == 'a') {
            final raw = node.attributes['href'] ?? '';
            final href =
                RegExp(
                  r'^(https?://|mailto:)',
                  caseSensitive: false,
                ).hasMatch(raw)
                ? normalizeExternalUrl(raw, allowMailto: true)
                : null;
            if (href == null) {
              result.addAll(children);
              continue;
            }
            result.add({'kind': 'link', 'href': href, 'inlines': children});
          } else {
            result.add({
              'kind': tag == 'del' ? 'strike' : tag,
              'inlines': children,
            });
          }
          continue;
        }
      }
      result.add({'kind': 'text', 'text': _text(node)});
    }
    return result;
  }
}

// Capture offsets only on original Line objects. A parser inside a quote or
// list receives derived lines, and its nodes cannot become placement controls.
class _SourceParagraph extends md.ParagraphSyntax {
  const _SourceParagraph(this.owner);
  final _NoteParser owner;
  @override
  md.Node? parse(md.BlockParser parser) {
    final first = parser.current;
    final node = super.parse(parser);
    owner.record(first, parser, node);
    return node;
  }
}

class _SourceList extends md.UnorderedListSyntax {
  const _SourceList(this.owner);
  final _NoteParser owner;
  @override
  md.Node parse(md.BlockParser parser) {
    final first = parser.current;
    final node = super.parse(parser);
    owner.record(first, parser, node);
    return node;
  }
}

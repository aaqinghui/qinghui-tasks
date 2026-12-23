// Markdown AST parser and renderer for assistant messages.
// Keeps links on the shared safe external-open channel and avoids HTML/script
// execution inside the WebView-hosted agent surface.
import 'package:flutter/gestures.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/agent.dart';
import '../../domain/services/external_url.dart';
import '../../platform/native_surfaces.dart';

class AgentMarkdownBody extends StatelessWidget {
  const AgentMarkdownBody({
    super.key,
    required this.document,
    required this.fallbackText,
    this.selectable = true,
  });

  final AgentMarkdownDocument? document;
  final String fallbackText;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final value = document;
    if (value != null && value.blocks.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ..._MarkdownBlocks(
            blocks: value.blocks,
            selectable: selectable,
          ).build(context),
          if (value.truncated)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.xs),
              child: Text(
                '内容较长，仅显示前面部分。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: QhPalette.of(context).mutedStrong,
                ),
              ),
            ),
        ],
      );
    }
    if (fallbackText.trim().isEmpty) return const SizedBox.shrink();
    return selectable
        ? SelectableText(
            fallbackText,
            style: Theme.of(context).textTheme.bodyLarge,
          )
        : Text(fallbackText, style: Theme.of(context).textTheme.bodyLarge);
  }
}

class _MarkdownBlocks {
  const _MarkdownBlocks({
    required this.blocks,
    required this.selectable,
    this.quote = false,
  });

  final List<Map<String, dynamic>> blocks;
  final bool selectable;
  final bool quote;

  List<Widget> build(BuildContext context) {
    final widgets = <Widget>[];
    for (var index = 0; index < blocks.length; index++) {
      final widget = _buildBlock(context, blocks[index]);
      if (widget == null) continue;
      if (widgets.isNotEmpty) {
        widgets.add(const SizedBox(height: QhSpacing.xs));
      }
      widgets.add(widget);
    }
    return widgets;
  }

  Widget? _buildBlock(BuildContext context, Map<String, dynamic> block) {
    final palette = QhPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final kind = block['kind'] as String? ?? '';
    switch (kind) {
      case 'heading':
        final level = (block['level'] as num?)?.toInt() ?? 1;
        final style = switch (level) {
          1 => textTheme.headlineSmall,
          2 => textTheme.titleLarge,
          3 => textTheme.titleMedium,
          _ => textTheme.titleSmall,
        };
        return _InlineParagraph(
          nodes: _inlineNodes(block['inlines']),
          style: style,
          selectable: selectable,
        );
      case 'paragraph':
        return _InlineParagraph(
          nodes: _inlineNodes(block['inlines']),
          style: quote
              ? textTheme.bodyMedium?.copyWith(color: palette.mutedStrong)
              : textTheme.bodyLarge,
          selectable: selectable,
        );
      case 'list':
        return _MarkdownList(block: block, selectable: selectable);
      case 'quote':
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.sm,
            QhSpacing.xs,
            QhSpacing.xs,
            QhSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border(left: BorderSide(color: palette.primary, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _MarkdownBlocks(
              blocks: _mapList(block['blocks']),
              selectable: selectable,
              quote: true,
            ).build(context),
          ),
        );
      case 'code':
        return _MarkdownCodeBlock(
          language: block['lang'] as String? ?? '',
          text: block['text'] as String? ?? '',
        );
      case 'table':
        return _MarkdownTable(block: block, selectable: selectable);
      case 'hr':
        return Divider(height: QhSpacing.md, color: palette.line);
      default:
        return null;
    }
  }
}

class _MarkdownList extends StatelessWidget {
  const _MarkdownList({required this.block, required this.selectable});

  final Map<String, dynamic> block;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final ordered = block['ordered'] == true;
    final start = (block['start'] as num?)?.toInt() ?? 1;
    final items = _mapList(block['items']);
    final palette = QhPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < items.length; index++)
          Padding(
            padding: EdgeInsets.only(
              bottom: index == items.length - 1 ? 0 : QhSpacing.xxs,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: _listMarker(
                      context,
                      items[index]['task'],
                      ordered ? '${start + index}.' : '•',
                      palette,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: _MarkdownBlocks(
                      blocks: _mapList(items[index]['blocks']),
                      selectable: selectable,
                    ).build(context),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _listMarker(
    BuildContext context,
    Object? task,
    String fallback,
    QhPalette palette,
  ) {
    if (task is Map) {
      final checked = task['checked'] == true;
      return Icon(
        checked
            ? Symbols.check_box_rounded
            : Symbols.check_box_outline_blank_rounded,
        size: 18,
        color: checked ? palette.green : palette.mutedStrong,
        semanticLabel: checked ? '已完成' : '未完成',
      );
    }
    return Text(
      fallback,
      style: Theme.of(
        context,
      ).textTheme.bodyLarge?.copyWith(color: palette.mutedStrong),
    );
  }
}

class _MarkdownCodeBlock extends StatelessWidget {
  const _MarkdownCodeBlock({required this.language, required this.text});

  final String language;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.md),
        border: Border.all(color: palette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: QhSpacing.sm,
              right: QhSpacing.xxs,
              top: QhSpacing.xxs,
              bottom: QhSpacing.xxs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    language.isEmpty ? '代码' : language,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: palette.mutedStrong,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '复制代码',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: text));
                    if (!context.mounted) return;
                    ScaffoldMessenger.maybeOf(
                      context,
                    )?.showSnackBar(const SnackBar(content: Text('代码已复制')));
                  },
                  icon: const Icon(Symbols.content_copy_rounded, size: 18),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.line),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(QhSpacing.sm),
            child: SelectableText(
              text.trimRight(),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkdownTable extends StatelessWidget {
  const _MarkdownTable({required this.block, required this.selectable});

  final Map<String, dynamic> block;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final align = (block['align'] as List?)?.whereType<String>().toList() ?? [];
    final header = _cellRows(block['header']).isEmpty
        ? const <List<Object?>>[]
        : _cellRows(block['header']).first;
    final rows = [for (final row in _cellRows(block['rows'])) row];
    if (header.isEmpty && rows.isEmpty) return const SizedBox.shrink();
    final columns = [
      header.length,
      ...rows.map((row) => row.length),
    ].fold<int>(0, (max, value) => value > max ? value : max);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: palette.line),
        borderRadius: BorderRadius.circular(QhRadii.md),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder(
            horizontalInside: BorderSide(color: palette.line),
            verticalInside: BorderSide(color: palette.line),
          ),
          children: [
            if (header.isNotEmpty)
              TableRow(
                decoration: BoxDecoration(color: palette.surface),
                children: [
                  for (var index = 0; index < columns; index++)
                    _cell(
                      context,
                      index < header.length ? header[index] : null,
                      align: index < align.length ? align[index] : 'left',
                      header: true,
                    ),
                ],
              ),
            for (final row in rows)
              TableRow(
                children: [
                  for (var index = 0; index < columns; index++)
                    _cell(
                      context,
                      index < row.length ? row[index] : null,
                      align: index < align.length ? align[index] : 'left',
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    Object? raw, {
    required String align,
    bool header = false,
  }) {
    final alignment = switch (align) {
      'center' => Alignment.center,
      'right' => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
    return Container(
      constraints: const BoxConstraints(minWidth: 72, maxWidth: 280),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(
        horizontal: QhSpacing.sm,
        vertical: QhSpacing.xs,
      ),
      child: _InlineParagraph(
        nodes: _inlineNodes(raw),
        style: header
            ? Theme.of(context).textTheme.labelLarge
            : Theme.of(context).textTheme.bodyMedium,
        selectable: selectable,
      ),
    );
  }

  List<List<Object?>> _cellRows(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is List) row,
    ];
  }
}

class _InlineParagraph extends StatefulWidget {
  const _InlineParagraph({
    required this.nodes,
    required this.style,
    required this.selectable,
  });

  final List<Map<String, dynamic>> nodes;
  final TextStyle? style;
  final bool selectable;

  @override
  State<_InlineParagraph> createState() => _InlineParagraphState();
}

class _InlineParagraphState extends State<_InlineParagraph> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void didUpdateWidget(covariant _InlineParagraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    _disposeRecognizers();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final palette = QhPalette.of(context);
    final base = widget.style ?? Theme.of(context).textTheme.bodyLarge!;
    final span = TextSpan(
      style: base,
      children: _inlineSpans(context, widget.nodes, base, palette),
    );
    if (widget.selectable) {
      return SelectableText.rich(span, style: base);
    }
    return Text.rich(span, style: base);
  }

  List<InlineSpan> _inlineSpans(
    BuildContext context,
    List<Map<String, dynamic>> nodes,
    TextStyle base,
    QhPalette palette,
  ) {
    final spans = <InlineSpan>[];
    for (final node in nodes) {
      final kind = node['kind'] as String? ?? 'text';
      switch (kind) {
        case 'text':
          spans.add(TextSpan(text: node['text'] as String? ?? ''));
          break;
        case 'break':
          spans.add(const TextSpan(text: '\n'));
          break;
        case 'code':
          spans.add(
            TextSpan(
              text: node['text'] as String? ?? '',
              style: base.copyWith(
                fontFamily: 'monospace',
                color: palette.primary,
                fontSize: (base.fontSize ?? 14) - 1,
              ),
            ),
          );
          break;
        case 'strong':
          spans.add(
            TextSpan(
              style: base.copyWith(fontWeight: FontWeight.w700),
              children: _inlineSpans(
                context,
                _inlineNodes(node['inlines']),
                base.copyWith(fontWeight: FontWeight.w700),
                palette,
              ),
            ),
          );
          break;
        case 'em':
          spans.add(
            TextSpan(
              style: base.copyWith(fontStyle: FontStyle.italic),
              children: _inlineSpans(
                context,
                _inlineNodes(node['inlines']),
                base.copyWith(fontStyle: FontStyle.italic),
                palette,
              ),
            ),
          );
          break;
        case 'strike':
          spans.add(
            TextSpan(
              style: base.copyWith(decoration: TextDecoration.lineThrough),
              children: _inlineSpans(
                context,
                _inlineNodes(node['inlines']),
                base.copyWith(decoration: TextDecoration.lineThrough),
                palette,
              ),
            ),
          );
          break;
        case 'link':
          final href = node['href'] as String? ?? '';
          final recognizer = TapGestureRecognizer()
            ..onTap = () => _openLink(context, href);
          _recognizers.add(recognizer);
          final linkStyle = base.copyWith(
            color: palette.primary,
            decoration: TextDecoration.underline,
          );
          final linkChildren = _withLinkRecognizer(
            _inlineSpans(
              context,
              _inlineNodes(node['inlines']),
              linkStyle,
              palette,
            ),
            recognizer,
          );
          spans.add(
            _SemanticLinkSpan(
              linkLabel: TextSpan(children: linkChildren).toPlainText(),
              linkRecognizer: recognizer,
              style: linkStyle,
              children: linkChildren,
            ),
          );
          break;
        default:
          final text = node['text'];
          if (text is String && text.isNotEmpty) {
            spans.add(TextSpan(text: text));
          }
          break;
      }
    }
    return spans;
  }

  List<InlineSpan> _withLinkRecognizer(
    List<InlineSpan> spans,
    TapGestureRecognizer recognizer,
  ) {
    return [
      for (final span in spans)
        if (span is TextSpan)
          TextSpan(
            text: span.text,
            style: span.style,
            recognizer: span.recognizer ?? recognizer,
            semanticsLabel: span.semanticsLabel,
            locale: span.locale,
            children: span.children == null
                ? null
                : _withLinkRecognizer(span.children!, recognizer),
          )
        else
          span,
    ];
  }

  Future<void> _openLink(BuildContext context, String href) async {
    final normalized = normalizeExternalUrl(href, allowMailto: true);
    if (normalized == null) return;
    final opened = await launchExternalUrl(
      normalized,
      allowMailto: normalized.startsWith('mailto:'),
    );
    if (opened || !context.mounted) return;
    await Clipboard.setData(ClipboardData(text: normalized));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text('无法打开链接，已复制：$normalized')));
  }
}

/// Keeps leaf recognizers for glyph hit testing while exposing one semantic
/// link node for the whole formatted link.
class _SemanticLinkSpan extends TextSpan {
  const _SemanticLinkSpan({
    required this.linkLabel,
    required this.linkRecognizer,
    super.style,
    super.children,
  });

  final String linkLabel;
  final TapGestureRecognizer linkRecognizer;

  @override
  void computeSemanticsInformation(
    List<InlineSpanSemanticsInformation> collector, {
    Locale? inheritedLocale,
    bool inheritedSpellOut = false,
  }) {
    collector.add(
      InlineSpanSemanticsInformation(
        linkLabel,
        semanticsLabel: linkLabel,
        recognizer: linkRecognizer,
      ),
    );
  }
}

List<Map<String, dynamic>> _inlineNodes(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final value in raw.whereType<Map>()) Map<String, dynamic>.from(value),
  ];
}

List<Map<String, dynamic>> _mapList(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final value in raw.whereType<Map>()) Map<String, dynamic>.from(value),
  ];
}

/// Copies the same visible content as the renderer without stripping literal
/// punctuation from code, task names, or links using Markdown regexes.
String agentPlainText(AgentMarkdownDocument document) {
  String inline(Object? raw) => _inlineNodes(raw).map((node) {
    if (node['kind'] == 'break') return '\n';
    return node['inlines'] != null
        ? inline(node['inlines'])
        : node['text'] as String? ?? '';
  }).join();
  String rows(Object? raw) => raw is List
      ? raw.whereType<List>().map((r) => r.map(inline).join('\t')).join('\n')
      : '';
  String blocks(List<Map<String, dynamic>> values) => values
      .map((block) {
        switch (block['kind']) {
          case 'quote':
            return blocks(_mapList(block['blocks']));
          case 'list':
            final items = _mapList(block['items']);
            final start = (block['start'] as num?)?.toInt() ?? 1;
            return [
              for (final (i, item) in items.indexed)
                '${block['ordered'] == true ? '${start + i}.' : '•'} ${blocks(_mapList(item['blocks']))}',
            ].join('\n');
          case 'table':
            return [
              rows(block['header']),
              rows(block['rows']),
            ].where((s) => s.isNotEmpty).join('\n');
          case 'code':
            return block['text'] as String? ?? '';
          case 'hr':
            return '—';
          default:
            return inline(block['inlines']);
        }
      })
      .join('\n\n');
  return blocks(document.blocks);
}

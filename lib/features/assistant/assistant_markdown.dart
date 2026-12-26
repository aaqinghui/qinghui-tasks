import 'package:qinghui_tasks/design/material.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/agent.dart';
import '../shared/markdown_blocks.dart';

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
          ...MarkdownBlocks(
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

/// Copies the same visible content as the renderer without stripping literal
/// punctuation from code, task names, or links using Markdown regexes.
String agentPlainText(AgentMarkdownDocument document) {
  String inline(Object? raw) => markdownNodes(raw).map((node) {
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
            return blocks(markdownNodes(block['blocks']));
          case 'list':
            final items = markdownNodes(block['items']);
            final start = (block['start'] as num?)?.toInt() ?? 1;
            return [
              for (final (i, item) in items.indexed)
                '${block['ordered'] == true ? '${start + i}.' : '•'} ${blocks(markdownNodes(item['blocks']))}',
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

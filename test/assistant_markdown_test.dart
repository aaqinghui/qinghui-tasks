import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/agent.dart';
import 'package:qinghui_tasks/features/assistant/assistant_markdown.dart';

void main() {
  testWidgets('renders assistant markdown AST blocks with theme typography', (
    tester,
  ) async {
    final document = AgentMarkdownDocument(
      id: 'message-1',
      blocks: const [
        {
          'kind': 'heading',
          'level': 2,
          'inlines': [
            {'kind': 'text', 'text': '今日安排'},
          ],
        },
        {
          'kind': 'paragraph',
          'inlines': [
            {'kind': 'text', 'text': '行内 '},
            {
              'kind': 'strong',
              'inlines': [
                {'kind': 'text', 'text': '粗体'},
              ],
            },
            {'kind': 'code', 'text': 'code()'},
            {
              'kind': 'link',
              'href': 'https://example.com',
              'inlines': [
                {'kind': 'text', 'text': '链接'},
              ],
            },
          ],
        },
        {
          'kind': 'list',
          'ordered': false,
          'start': 1,
          'items': [
            {
              'blocks': [
                {
                  'kind': 'paragraph',
                  'inlines': [
                    {'kind': 'text', 'text': '普通项目'},
                  ],
                },
              ],
            },
            {
              'task': {'checked': true},
              'blocks': [
                {
                  'kind': 'paragraph',
                  'inlines': [
                    {'kind': 'text', 'text': '已完成项目'},
                  ],
                },
              ],
            },
          ],
        },
        {
          'kind': 'quote',
          'blocks': [
            {
              'kind': 'paragraph',
              'inlines': [
                {'kind': 'text', 'text': '引用内容'},
              ],
            },
          ],
        },
        {'kind': 'code', 'lang': 'dart', 'text': 'print(1);'},
        {
          'kind': 'table',
          'align': ['left', 'center'],
          'header': [
            [
              [
                {'kind': 'text', 'text': '时间'},
              ],
              [
                {'kind': 'text', 'text': '安排'},
              ],
            ],
          ],
          'rows': [
            [
              [
                {'kind': 'text', 'text': '09:00'},
              ],
              [
                {'kind': 'text', 'text': '周会'},
              ],
            ],
          ],
        },
        {'kind': 'hr'},
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: AgentMarkdownBody(document: document, fallbackText: ''),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('今日安排'), findsOneWidget);
    expect(find.text('普通项目'), findsOneWidget);
    expect(find.text('已完成项目'), findsOneWidget);
    expect(find.text('引用内容'), findsOneWidget);
    expect(find.text('dart'), findsOneWidget);
    expect(find.text('print(1);'), findsOneWidget);
    expect(find.text('时间', findRichText: true), findsOneWidget);
    expect(find.text('周会', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/agent.dart';
import 'package:qinghui_tasks/features/assistant/assistant_markdown.dart';

void main() {
  testWidgets(
    'message cards retain selectable code when body taps are handled elsewhere',
    (tester) async {
      const doc = AgentMarkdownDocument(
        id: 'code',
        blocks: [
          {'kind': 'code', 'text': 'print(1)'},
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: QhTheme.light(),
          home: const Scaffold(
            body: AgentMarkdownBody(
              document: doc,
              fallbackText: '',
              selectable: false,
            ),
          ),
        ),
      );
      expect(find.byType(SelectableText), findsOneWidget);
      expect(find.byTooltip('复制代码'), findsOneWidget);
    },
  );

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

  testWidgets('markdown links reuse shared external URL normalization', (
    tester,
  ) async {
    const channel = MethodChannel('qinghui/native_surfaces');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    const document = AgentMarkdownDocument(
      id: 'message-link',
      blocks: [
        {
          'kind': 'paragraph',
          'inlines': [
            {
              'kind': 'link',
              'href': 'example.com/notes',
              'inlines': [
                {'kind': 'text', 'text': '外链'},
              ],
            },
          ],
        },
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: const Scaffold(
          body: AgentMarkdownBody(document: document, fallbackText: ''),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('外链', findRichText: true));
    await tester.pumpAndSettle();

    expect(calls, hasLength(1));
    expect(calls.single.method, 'openUrl');
    expect(calls.single.arguments, {'url': 'https://example.com/notes'});

    calls.clear();
    const mailDocument = AgentMarkdownDocument(
      id: 'message-mail',
      blocks: [
        {
          'kind': 'paragraph',
          'inlines': [
            {
              'kind': 'link',
              'href': 'MAILTO:me@example.com',
              'inlines': [
                {'kind': 'text', 'text': '邮件'},
              ],
            },
          ],
        },
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: const Scaffold(
          body: AgentMarkdownBody(document: mailDocument, fallbackText: ''),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('邮件', findRichText: true));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(calls.single.arguments, {'url': 'mailto:me@example.com'});
  });
  testWidgets('formatted markdown link exposes one semantic link node', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const document = AgentMarkdownDocument(
      id: 'message-formatted-link',
      blocks: [
        {
          'kind': 'paragraph',
          'inlines': [
            {'kind': 'text', 'text': '查看 '},
            {
              'kind': 'link',
              'href': 'https://example.com/docs',
              'inlines': [
                {
                  'kind': 'strong',
                  'inlines': [
                    {'kind': 'text', 'text': '重要'},
                  ],
                },
                {'kind': 'text', 'text': '链接'},
              ],
            },
            {'kind': 'text', 'text': ' 说明'},
          ],
        },
      ],
    );
    for (final selectable in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: QhTheme.light(),
          home: Scaffold(
            body: AgentMarkdownBody(
              document: document,
              fallbackText: '',
              selectable: selectable,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final root = tester.getSemantics(find.byType(AgentMarkdownBody));
      final nodes = <SemanticsNode>[];
      void visit(SemanticsNode node) {
        nodes.add(node);
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      visit(root);
      final links = nodes.where((node) => node.label == '重要链接').toList();
      expect(links, hasLength(1));
      expect(
        links.single.getSemanticsData().hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(nodes.where((node) => node.label == '重要'), isEmpty);
      expect(nodes.where((node) => node.label == '链接'), isEmpty);
    }
    semantics.dispose();
  });
}

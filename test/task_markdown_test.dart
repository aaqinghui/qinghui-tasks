import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/services/task_markdown.dart';

void main() {
  test(
    'visible labels omit syntax and destinations but retain code and image alt text',
    () {
      const source =
          '## 出发\n\n今天**准备**，看[攻略](https://example.org/path)和![地图](https://example.org/img)。\n\n> `a_b`\n\n~~完成~~';
      expect(taskNoteSummary(source), '出发 今天准备，看攻略和地图。 a_b 完成');
      final doc = TaskMarkdown.parse(source);
      expect(doc.blocks.map((b) => b['kind']), [
        'heading',
        'paragraph',
        'quote',
        'paragraph',
      ]);
      expect(doc.blocks.last['inlines'].first['kind'], 'strike');
      expect(
        doc.blocks[1]['inlines'].toString(),
        contains('https://example.org/path'),
      );
      expect(doc.blocks.toString(), isNot(contains('https://example.org/img')));
      expect(
        TaskMarkdown.parse('[点我](javascript:alert(1))').blocks.toString(),
        isNot(contains('kind: link')),
      );
      expect(taskNoteSummary('普通说明，价格 2 < 3 & 5 > 1'), '普通说明，价格 2 < 3 & 5 > 1');
    },
  );
  test('tables and nested list text share block and search projections', () {
    const source =
        '| 日期 | 行程 |\n| --- | --- |\n| 周六 | **西湖** |\n\n1. 景点\n   - 湖边\n2. 晚餐';
    final doc = TaskMarkdown.parse(source);
    expect(doc.blocks.map((b) => b['kind']), ['table', 'list']);
    expect(taskNoteSummary(source), contains('日期 行程 周六 西湖'));
    expect(doc.visible, contains('湖边'));
    expect(doc.blocks.last['ordered'], true);
  });
  test('only the first standalone top-level marker controls real items', () {
    const marker = TaskMarkdown.marker;
    for (final source in [
      '前文\n$marker',
      '> $marker',
      '- $marker',
      '`$marker`',
      '    $marker',
      '```\n$marker\n```',
      '\\$marker',
    ]) {
      expect(TaskMarkdown.parse(source).placement, isNull, reason: source);
    }
    const source = '🌟\r\n\r\n$marker\r\n\r\n$marker';
    final doc = TaskMarkdown.parse(source);
    expect(doc.placement!.start, source.indexOf(marker));
    expect(taskNoteSummary(source), '🌟 $marker');
  });
  test(
    'handwritten checklists remain readable text without creating a placement',
    () {
      const raw = '前言\r\n\r\n- [X] 甲\r\n- [ ] 乙\n\n结尾  \n';
      final parsed = TaskMarkdown.parse(raw);
      expect(parsed.placement, isNull);
      expect(parsed.visible, contains('[X] 甲'));
      expect(parsed.visible, contains('[ ] 乙'));
      expect(parsed.blocks.last['offset'], raw.indexOf('结尾'));
      for (final source in [
        '```\n- [ ] 代码\n```',
        '> - [x] 引用',
        '- [x] 甲\n  - [ ] 子项',
        '- [ ] 甲\n- 乙',
        '- [ ] 甲\n  说明',
        '- [ ]  ',
      ]) {
        final doc = TaskMarkdown.parse(source);
        expect(doc.placement, isNull, reason: source);
        expect(
          doc.blocks.where((b) => b['kind'] == 'checklist'),
          isEmpty,
          reason: source,
        );
        expect(doc.visible, contains('['), reason: source);
      }
      const existing = '{{checklist}}\n\n- [x] 新增';
      final doc = TaskMarkdown.parse(existing);
      expect(doc.blocks.map((b) => b['kind']), ['checklist', 'list']);
      expect(doc.visible, contains('[x] 新增'));
    },
  );
  test(
    'Markdown reading retains source offsets across Unicode and mixed line endings',
    () {
      const raw = '🌟**开会**\r\n\r\n1. 记录\r\n2. 整理\n\n{{checklist}}\n\n**结论**';
      final doc = TaskMarkdown.parse(raw);
      expect(doc.blocks.map((b) => b['kind']), [
        'paragraph',
        'list',
        'checklist',
        'paragraph',
      ]);
      expect(doc.blocks.first['offset'], 0);
      expect(doc.blocks[1]['offset'], raw.indexOf('1.'));
      expect(doc.placement!.start, raw.indexOf('{{checklist}}'));
      expect(
        doc.placement!.end,
        raw.indexOf('{{checklist}}') + TaskMarkdown.marker.length,
      );
      expect(doc.blocks.last['offset'], raw.indexOf('**结论'));
      expect(taskNoteSummary(raw), '🌟开会 记录 整理 结论');
    },
  );
  test('oversize notes retain source without partial controls', () {
    final source = '## 标题\n\n${'x' * 65536}';
    expect(TaskMarkdown.parse(source).visible, source);
  });
}

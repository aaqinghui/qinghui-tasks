import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/services/task_markdown.dart';
import 'package:qinghui_tasks/features/tasks/task_note_format.dart';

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
    'flat conversion preserves mixed endings and never consumes unrelated rows',
    () {
      const raw = '前言\r\n\r\n- [X] 甲\r\n- [ ] 乙\n\n结尾  \n';
      final candidate = TaskMarkdown.parse(raw).conversions.single;
      expect(candidate.rows.map((r) => r.checked), [true, false]);
      expect(
        convertNoteList(raw, candidate)!.text,
        '前言\r\n\r\n{{checklist}}\n\n结尾  \n',
      );
      for (final source in [
        '```\n- [ ] 代码\n```',
        '> - [x] 引用',
        '- [x] 甲\n  - [ ] 子项',
        '- [ ] 甲\n- 乙',
        '- [ ] 甲\n  说明',
        '- [ ]  ',
      ]) {
        expect(TaskMarkdown.parse(source).conversions, isEmpty, reason: source);
      }
      const existing = '{{checklist}}\n\n- [x] 新增';
      expect(
        convertNoteList(
          existing,
          TaskMarkdown.parse(existing).conversions.single,
        )!.text,
        '{{checklist}}\n\n',
      );
    },
  );
  test('formatting wraps the selection and preserves Unicode and CRLF', () {
    const value = TextEditingValue(
      text: '🌟开会\r\n记录',
      selection: TextSelection(baseOffset: 2, extentOffset: 4),
    );
    final bold = formatNote(value, NoteFormat.bold)!;
    expect(bold.text, '🌟**开会**\r\n记录');
    expect(bold.selection.textInside(bold.text), '开会');
    final numbered = formatNote(
      value.copyWith(
        selection: const TextSelection(baseOffset: 0, extentOffset: 8),
      ),
      NoteFormat.number,
    )!;
    expect(numbered.text, '1. 🌟开会\r\n2. 记录');
    final placed = formatNote(value, NoteFormat.placement)!;
    expect(placed.text, '🌟\r\n\r\n{{checklist}}\r\n\r\n开会\r\n记录');
    final moved = formatNote(
      placed.copyWith(selection: const TextSelection.collapsed(offset: 0)),
      NoteFormat.placement,
    )!;
    expect(moved.text.startsWith('{{checklist}}'), isTrue);
    expect(TaskMarkdown.marker.allMatches(moved.text), hasLength(1));
    expect(
      formatNote(
        const TextEditingValue(
          text: '```\nabc\n```',
          selection: TextSelection.collapsed(offset: 5),
        ),
        NoteFormat.placement,
      ),
      isNull,
    );
  });
  test('oversize notes retain source without partial controls', () {
    final source = '## 标题\n\n${'x' * 65536}';
    expect(TaskMarkdown.parse(source).visible, source);
  });
}

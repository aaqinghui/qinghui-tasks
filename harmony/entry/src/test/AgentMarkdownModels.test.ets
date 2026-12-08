import { describe, expect, it } from '@ohos/hypium';
import { MarkdownBlock, markdownPlainText, parseMarkdownEvent } from '../main/ets/agent/AgentMarkdownModels';

export default function agentMarkdownModelsTest() {
  describe('AgentMarkdownModels', () => {
    it('flattensMarkdownBlocksToPlainText', 0, () => {
      const blocks: MarkdownBlock[] = [
        { kind: 'heading', level: 2, inlines: [{ kind: 'text', text: '标题' }] },
        {
          kind: 'paragraph',
          inlines: [
            { kind: 'text', text: '普通' },
            { kind: 'strong', inlines: [{ kind: 'text', text: '粗体' }] },
            {
              kind: 'link',
              href: 'https://example.com',
              inlines: [{ kind: 'text', text: '链接' }]
            },
            { kind: 'break' }
          ]
        },
        {
          kind: 'list',
          items: [
            { blocks: [{ kind: 'paragraph', inlines: [{ kind: 'text', text: '项目' }] }] },
            {
              task: { checked: true },
              blocks: [{ kind: 'paragraph', inlines: [{ kind: 'text', text: '完成' }] }]
            }
          ]
        },
        {
          kind: 'list',
          ordered: true,
          start: 3,
          items: [
            { blocks: [{ kind: 'paragraph', inlines: [{ kind: 'text', text: '第一' }] }] },
            { blocks: [{ kind: 'paragraph', inlines: [{ kind: 'text', text: '第二' }] }] }
          ]
        },
        {
          kind: 'quote',
          blocks: [{ kind: 'paragraph', inlines: [{ kind: 'text', text: '引用' }] }]
        },
        { kind: 'code', lang: 'kotlin', text: 'val x = 1' },
        {
          kind: 'table',
          header: [
            [{ kind: 'text', text: '时间' }],
            [{ kind: 'text', text: '安排' }]
          ],
          rows: [[
            [{ kind: 'text', text: '09:00' }],
            [{ kind: 'text', text: '回学校' }]
          ]]
        },
        { kind: 'hr' }
      ];

      expect(markdownPlainText(blocks)).assertEqual(
        '标题\n' +
        '普通粗体链接\n\n' +
        '• 项目\n' +
        '☑ 完成\n' +
        '3. 第一\n' +
        '4. 第二\n' +
        '引用\n' +
        'val x = 1\n' +
        '时间 | 安排 | \n' +
        '09:00 | 回学校 |'
      );
    });

    it('parsesMarkdownEventsAndRejectsInvalidJson', 0, () => {
      const event = parseMarkdownEvent('{"type":"agentMarkdown","conversationId":"c1","reset":true,"messages":[{"id":"m1","blocks":[]}],"streaming":null}');
      expect(event !== undefined).assertTrue();
      expect(event?.conversationId).assertEqual('c1');
      expect(event?.reset).assertTrue();
      expect(event?.messages?.length).assertEqual(1);
      expect(parseMarkdownEvent('{oops') === undefined).assertTrue();
    });
  });
}

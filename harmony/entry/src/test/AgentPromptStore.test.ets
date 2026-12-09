import { describe, expect, it } from '@ohos/hypium';
import {
  AgentPrompt,
  AgentPromptLibrary,
  AgentPromptSeedResult,
} from '../main/ets/agent/AgentPromptModels';

function repeat(char: string, count: number): string {
  let value = '';
  for (let index = 0; index < count; index += 1) {
    value += char;
  }
  return value;
}

export default function agentPromptStoreTest() {
  describe('AgentPromptLibrary', () => {
    it('seedsFourUniversalDefaultsOnFirstAccess', 0, () => {
      const result: AgentPromptSeedResult = AgentPromptLibrary.ensureSeeded([], false, 1000);
      expect(result.changed).assertTrue();
      expect(result.seeded).assertTrue();
      expect(result.prompts.length).assertEqual(4);
      expect(result.prompts[0].id).assertEqual('seed-today-incomplete');
      expect(result.prompts[0].label).assertEqual('今天未完成');
      expect(result.prompts[0].content).assertEqual('今天还有哪些任务没完成？');
      expect(result.prompts[1].id).assertEqual('seed-plan-three');
      expect(result.prompts[1].label).assertEqual('规划今天');
      expect(result.prompts[1].content).assertEqual('帮我规划今天最重要的三件事');
      expect(result.prompts[2].id).assertEqual('seed-week-done');
      expect(result.prompts[2].label).assertEqual('本周回顾');
      expect(result.prompts[2].content).assertEqual('这周完成了哪些任务？');
      expect(result.prompts[3].id).assertEqual('seed-remind-meeting');
      expect(result.prompts[3].label).assertEqual('添加提醒');
      expect(result.prompts[3].content).assertEqual('明天上午十点提醒我开会');
      expect(result.prompts[0].createdAt).assertEqual(1000);
    });

    it('replacesLegacySeedsAndKeepsUserPrompts', 0, () => {
      const legacy: AgentPrompt[] = [
        new AgentPrompt('seed-weekly-report', '交周报', '明天下午三点提醒我交周报', 1, 1),
        new AgentPrompt('seed-week-incomplete', '本周未完成', '这周还有哪些没完成的任务', 1, 1),
        new AgentPrompt('seed-move-task', '移动任务', '把「整理书桌」移到生活清单', 1, 1),
        new AgentPrompt('mine', '我的提示', '帮我看看明天的安排', 2, 2),
      ];
      const result = AgentPromptLibrary.ensureSeeded(legacy, true, 3000);
      expect(result.changed).assertTrue();
      expect(result.prompts.length).assertEqual(5);
      expect(result.prompts[0].id).assertEqual('seed-today-incomplete');
      expect(result.prompts[4].id).assertEqual('mine');
      expect(result.prompts[4].content).assertEqual('帮我看看明天的安排');
      expect(result.prompts.some((item: AgentPrompt) => item.id === 'seed-move-task')).assertFalse();
    });

    it('keepsEditedLegacySeedContent', 0, () => {
      const legacy: AgentPrompt[] = [
        new AgentPrompt('seed-weekly-report', '我的周报', '改过的内容', 1, 1),
        new AgentPrompt('seed-move-task', '移动任务', '把「整理书桌」移到生活清单', 1, 1),
      ];
      const result = AgentPromptLibrary.ensureSeeded(legacy, true, 3500);
      expect(result.changed).assertTrue();
      expect(result.prompts.some((item: AgentPrompt) =>
        item.label === '我的周报' && item.content === '改过的内容')).assertTrue();
      expect(result.prompts.some((item: AgentPrompt) => item.id === 'seed-move-task')).assertFalse();
      expect(result.prompts.some((item: AgentPrompt) => item.id === 'seed-today-incomplete')).assertTrue();
    });

    it('doesNotReseedAnIntentionallyEmptyLibrary', 0, () => {
      const empty = AgentPromptLibrary.ensureSeeded([], true, 2000);
      expect(empty.changed).assertFalse();
      expect(empty.prompts.length).assertEqual(0);
      expect(empty.seeded).assertTrue();
    });

    it('keepsExistingPromptsAndMarksSeeded', 0, () => {
      const existing: AgentPrompt[] = [
        new AgentPrompt('a', '标签', '内容', 1, 1),
      ];
      const result = AgentPromptLibrary.ensureSeeded(existing, false, 2000);
      expect(result.changed).assertTrue();
      expect(result.prompts.length).assertEqual(1);
      expect(result.prompts[0].id).assertEqual('a');
    });

    it('addsUpdatesAndDeletesPrompts', 0, () => {
      const seeded = AgentPromptLibrary.seed(1000);
      const added = AgentPromptLibrary.add(seeded, '  新提示  ', '  新内容  ', 'new-id', 2000);
      expect(added.length).assertEqual(5);
      expect(added[4].label).assertEqual('新提示');
      expect(added[4].content).assertEqual('新内容');
      expect(added[4].createdAt).assertEqual(2000);

      const updated = AgentPromptLibrary.update(added, 'new-id', '改名', '改内容', 3000);
      const found = AgentPromptLibrary.find(updated, 'new-id');
      expect(found === undefined).assertFalse();
      if (found !== undefined) {
        expect(found.label).assertEqual('改名');
        expect(found.content).assertEqual('改内容');
        expect(found.createdAt).assertEqual(2000);
        expect(found.updatedAt).assertEqual(3000);
      }

      const stale = AgentPromptLibrary.update(updated, 'new-id', '再改', '再改内容', 500);
      const staleFound = AgentPromptLibrary.find(stale, 'new-id');
      expect(staleFound === undefined).assertFalse();
      if (staleFound !== undefined) {
        expect(staleFound.updatedAt).assertEqual(3000);
      }

      const removed = AgentPromptLibrary.delete(updated, 'new-id');
      expect(removed.length).assertEqual(4);
      expect(AgentPromptLibrary.find(removed, 'new-id') === undefined).assertTrue();
    });

    it('serializesAndParsesWithoutLosingFields', 0, () => {
      const seeded = AgentPromptLibrary.seed(1234);
      const parsed = AgentPromptLibrary.parse(AgentPromptLibrary.serialize(seeded));
      expect(parsed.length).assertEqual(4);
      expect(parsed[1].id).assertEqual('seed-plan-three');
      expect(parsed[1].label).assertEqual('规划今天');
      expect(parsed[1].createdAt).assertEqual(1234);
    });

    it('returnsEmptyListForCorruptedJson', 0, () => {
      expect(AgentPromptLibrary.parse('not json').length).assertEqual(0);
      expect(AgentPromptLibrary.parse('{"label":"x"}').length).assertEqual(0);
      expect(AgentPromptLibrary.parse('').length).assertEqual(0);
      expect(AgentPromptLibrary.parse('[{"id":"a","label":"","content":"x"}]').length).assertEqual(0);
    });

    it('validatesLabelAndContentLength', 0, () => {
      expect(AgentPromptLibrary.validate('', '内容')).assertEqual('标签不能为空');
      expect(AgentPromptLibrary.validate('   ', '内容')).assertEqual('标签不能为空');
      expect(AgentPromptLibrary.validate(repeat('字', 21), '内容').length > 0).assertTrue();
      expect(AgentPromptLibrary.validate(repeat('字', 20), '内容')).assertEqual('');
      expect(AgentPromptLibrary.validate('标签', '')).assertEqual('内容不能为空');
      expect(AgentPromptLibrary.validate('标签', repeat('字', 2001)).length > 0).assertTrue();
      expect(AgentPromptLibrary.validate('标签', repeat('字', 2000))).assertEqual('');
    });
  });
}

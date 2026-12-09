import { describe, expect, it } from '@ohos/hypium';
import { AgentCustomModel } from '../main/ets/agent/AgentSettingsModels';
import {
  AgentModelEntry,
  AgentProviderProfile,
  AgentProviderProfileLogic,
} from '../main/ets/agent/AgentProviderProfiles';

function profile(
  id: string,
  name: string,
  models: AgentModelEntry[],
  selected: string,
  enabled: boolean = true,
): AgentProviderProfile {
  return new AgentProviderProfile(id, 'custom', name, 'openai-completions',
    'https://example.com/v1', enabled, models, selected);
}

export default function agentProviderProfileTest() {
  describe('AgentProviderProfileLogic', () => {
    it('roundTripsProfilesThroughJson', 0, () => {
      const original = new AgentProviderProfile(
        'p1',
        'deepseek',
        'DeepSeek 主力',
        'openai-completions',
        'https://api.deepseek.com',
        true,
        [new AgentModelEntry('deepseek-chat', 'Chat'), new AgentModelEntry('deepseek-reasoner', '')],
        'deepseek-chat',
      );
      const decoded = AgentProviderProfileLogic.decode(
        AgentProviderProfileLogic.encode([original]),
      );
      expect(decoded.length).assertEqual(1);
      expect(decoded[0].id).assertEqual('p1');
      expect(decoded[0].preset).assertEqual('deepseek');
      expect(decoded[0].name).assertEqual('DeepSeek 主力');
      expect(decoded[0].api).assertEqual('openai-completions');
      expect(decoded[0].baseUrl).assertEqual('https://api.deepseek.com');
      expect(decoded[0].enabled).assertTrue();
      expect(decoded[0].models.length).assertEqual(2);
      expect(decoded[0].models[1].displayName()).assertEqual('deepseek-reasoner');
      expect(decoded[0].selectedModel).assertEqual('deepseek-chat');
    });

    it('dropsInvalidAndDuplicateRows', 0, () => {
      const raw = '[{"id":"p1","preset":"deepseek","api":"openai-completions",' +
        '"models":[{"id":"a","name":"A"},{"id":"a","name":"Duplicate"},{"id":"","name":"x"}]},' +
        '{"id":"p1","preset":"openai"},{"preset":"openai"}]';
      const decoded = AgentProviderProfileLogic.decode(raw);
      expect(decoded.length).assertEqual(1);
      expect(decoded[0].models.length).assertEqual(1);
      expect(decoded[0].models[0].name).assertEqual('A');
      expect(decoded[0].selectedModel).assertEqual('');
    });

    it('fallsBackToProviderDefaultsAndCustomPreset', 0, () => {
      const decoded = AgentProviderProfileLogic.decode(
        '[{"id":"p1","preset":"unknown","api":"nope","name":"","baseUrl":""}]',
      );
      expect(decoded.length).assertEqual(1);
      expect(decoded[0].preset).assertEqual('custom');
      expect(decoded[0].api).assertEqual('openai-completions');
      expect(decoded[0].name).assertEqual('自定义');
      expect(decoded[0].baseUrl).assertEqual('');
    });

    it('buildsUniqueProviderNames', 0, () => {
      const existing = [profile('p1', 'OpenAI', [], ''), profile('p2', 'OpenAI 2', [], '')];
      expect(AgentProviderProfileLogic.uniqueName(existing, 'OpenAI')).assertEqual('OpenAI 3');
      expect(AgentProviderProfileLogic.uniqueName(existing, '   ')).assertEqual('提供商');
      expect(AgentProviderProfileLogic.uniqueName([], ' Anthropic ')).assertEqual('Anthropic');
    });

    it('mergesModelsWithoutReplacingExistingNames', 0, () => {
      const target = profile('p1', '自定义', [new AgentModelEntry('a', 'A')], 'a');
      const merged = AgentProviderProfileLogic.mergeModels(target, [
        new AgentModelEntry('a', '重复'),
        new AgentModelEntry('b', ''),
        new AgentModelEntry('  ', 'invalid'),
      ]);
      expect(merged.models.length).assertEqual(2);
      expect(merged.models[0].name).assertEqual('A');
      expect(merged.models[1].id).assertEqual('b');
      expect(merged.selectedModel).assertEqual('a');
    });

    it('selectsTheNextModelWhenTheCurrentOneIsRemoved', 0, () => {
      const target = profile('p1', '自定义',
        [new AgentModelEntry('a', 'A'), new AgentModelEntry('b', 'B')], 'a');
      const removed = AgentProviderProfileLogic.withoutModel(target, 'a');
      expect(removed.models.length).assertEqual(1);
      expect(removed.selectedModel).assertEqual('b');

      const withAnother = AgentProviderProfileLogic.withModel(removed, new AgentModelEntry('c', 'C'));
      expect(withAnother.models.length).assertEqual(2);
      expect(withAnother.selectedModel).assertEqual('b');
      expect(AgentProviderProfileLogic.normalizeModel('  ', 'x') === undefined).assertTrue();
    });

    it('protectsTheLastEnabledProfile', 0, () => {
      const first = profile('p1', 'A', [], '');
      const second = profile('p2', 'B', [], '');
      expect(AgentProviderProfileLogic.setEnabled([first, second], 'p1', false) !== undefined)
        .assertTrue();
      expect(AgentProviderProfileLogic.setEnabled([first], 'p1', false) === undefined)
        .assertTrue();
      const next = AgentProviderProfileLogic.setEnabled([first, second], 'p1', false);
      expect(next !== undefined).assertTrue();
      if (next !== undefined) {
        expect(next[0].enabled).assertFalse();
        expect(next[1].enabled).assertTrue();
        const active = AgentProviderProfileLogic.active(next, 'missing');
        expect(active === undefined).assertFalse();
        if (active !== undefined) {
          expect(active.id).assertEqual('p2');
        }
      }
    });

    it('migratesCustomModelsAndTheSelectedModel', 0, () => {
      const entries = AgentProviderProfileLogic.modelsFor(
        [new AgentCustomModel('deepseek', 'openai-completions', 'deepseek-chat', 'Chat')],
        'deepseek',
        'openai-completions',
        'custom-model',
      );
      expect(entries.length).assertEqual(2);
      expect(entries[0].id).assertEqual('deepseek-chat');
      expect(entries[0].name).assertEqual('Chat');
      expect(entries[1].id).assertEqual('custom-model');
    });

    it('decodesAndEncodesTheProviderKeyMap', 0, () => {
      const map: Map<string, string> = new Map<string, string>();
      map.set('p1', 'key-one');
      map.set('p2', 'key-two');
      const decoded = AgentProviderProfileLogic.decodeKeyMap(
        AgentProviderProfileLogic.encodeKeyMap(map),
      );
      expect(decoded !== undefined).assertTrue();
      if (decoded !== undefined) {
        expect(decoded.get('p1')).assertEqual('key-one');
        expect(decoded.get('p2')).assertEqual('key-two');
      }
      expect(AgentProviderProfileLogic.decodeKeyMap('plain-legacy-key') === undefined).assertTrue();
      expect(AgentProviderProfileLogic.decodeKeyMap('[]') === undefined).assertTrue();
    });
  });
}

import { describe, expect, it } from '@ohos/hypium';
import { AgentCustomModel, AgentSettingsDraft } from '../main/ets/agent/AgentSettingsModels';
import {
  AgentConfigDefaults,
  AgentModelConfigLogic,
  AgentRawConfig,
  AgentStoredConfig,
} from '../main/ets/agent/AgentModelConfigModels';

function raw(
  provider: string,
  api: string,
  baseUrl: string,
  model: string,
  keyProvider: string = '',
  thinkingLevel: string = '',
  customModelsJson: string = '',
  customModelsPresent: boolean = false,
): AgentRawConfig {
  return new AgentRawConfig(
    provider, api, baseUrl, model, keyProvider, thinkingLevel,
    customModelsJson, customModelsPresent,
  );
}

const OPENCODE_URL = 'https://opencode.ai/inference/go/openai/v1';
const DEFAULT_MODEL = 'deepseek-v4.1-flash';

interface CustomModelFixture {
  provider: string;
  api: string;
  id: string;
  name: string;
}

export default function agentModelConfigTest() {
  describe('AgentModelConfig', () => {
    it('fillsDefaultsForEmptyConfig', 0, () => {
      const result = AgentModelConfigLogic.migrate(raw('', '', OPENCODE_URL, DEFAULT_MODEL));
      expect(result.changed).assertTrue();
      expect(result.config.provider).assertEqual(AgentConfigDefaults.PROVIDER);
      expect(result.config.api).assertEqual(AgentConfigDefaults.API);
      expect(result.config.baseUrl).assertEqual(OPENCODE_URL);
      expect(result.config.model).assertEqual(DEFAULT_MODEL);
      expect(result.config.keyProvider).assertEqual(AgentConfigDefaults.PROVIDER);
      expect(result.config.thinkingLevel).assertEqual(AgentConfigDefaults.THINKING_LEVEL);
      expect(result.config.customModels.length).assertEqual(0);
    });

    it('infersProviderFromLegacyBaseUrl', 0, () => {
      const deepseek = AgentModelConfigLogic.migrate(
        raw('', '', 'https://api.deepseek.com', 'deepseek-chat'),
      );
      expect(deepseek.config.provider).assertEqual('deepseek');
      expect(deepseek.config.api).assertEqual('openai-completions');
      expect(deepseek.config.keyProvider).assertEqual('deepseek');

      const openai = AgentModelConfigLogic.migrate(
        raw('', '', 'https://api.openai.com/v1', 'gpt-test'),
      );
      expect(openai.config.provider).assertEqual('openai');
      expect(openai.config.api).assertEqual('openai-responses');

      const anthropic = AgentModelConfigLogic.migrate(
        raw('', '', 'https://api.anthropic.com', 'claude-test'),
      );
      expect(anthropic.config.provider).assertEqual('anthropic');
      expect(anthropic.config.api).assertEqual('anthropic-messages');

      const google = AgentModelConfigLogic.migrate(
        raw('', '', 'https://generativelanguage.googleapis.com/v1beta', 'gemini-test'),
      );
      expect(google.config.provider).assertEqual('google');
      expect(google.config.api).assertEqual('google-generative-ai');
    });

    it('infersCustomProviderAndKeepsLegacyModel', 0, () => {
      const result = AgentModelConfigLogic.migrate(
        raw('', '', 'https://proxy.example.com/v1', 'my-model'),
      );
      expect(result.config.provider).assertEqual('custom');
      expect(result.config.api).assertEqual('openai-completions');
      expect(result.config.baseUrl).assertEqual('https://proxy.example.com/v1');
      expect(result.config.customModels.length).assertEqual(1);
      expect(result.config.customModels[0].id).assertEqual('my-model');
      expect(result.config.customModels[0].provider).assertEqual('custom');
    });

    it('addsUnknownLegacyModelToCustomModels', 0, () => {
      const known = AgentModelConfigLogic.migrate(raw('', '', OPENCODE_URL, DEFAULT_MODEL));
      expect(known.config.customModels.length).assertEqual(0);

      const unknown = AgentModelConfigLogic.migrate(raw('', '', OPENCODE_URL, 'my-private-model'));
      expect(unknown.config.customModels.length).assertEqual(1);
      expect(unknown.config.customModels[0].provider).assertEqual('opencode-go');
      expect(unknown.config.customModels[0].api).assertEqual('openai-completions');
      expect(unknown.config.customModels[0].id).assertEqual('my-private-model');
    });

    it('leavesNewFormatModelsAlone', 0, () => {
      const result = AgentModelConfigLogic.migrate(
        raw('opencode-go', 'openai-completions', OPENCODE_URL, 'my-private-model', 'opencode-go',
          'medium', '[]', true),
      );
      expect(result.changed).assertFalse();
      expect(result.config.customModels.length).assertEqual(0);
    });

    it('deduplicatesCustomModels', 0, () => {
      const fixtures: CustomModelFixture[] = [
        { provider: 'opencode-go', api: 'openai-completions', id: 'my-model', name: 'My Model' },
        { provider: 'opencode-go', api: 'openai-completions', id: 'my-model', name: 'Duplicate' },
      ];
      const json = JSON.stringify(fixtures);
      const result = AgentModelConfigLogic.migrate(
        raw('opencode-go', 'openai-completions', OPENCODE_URL, DEFAULT_MODEL, 'opencode-go',
          'medium', json, true),
      );
      expect(result.config.customModels.length).assertEqual(1);
      expect(result.config.customModels[0].name).assertEqual('My Model');
    });

    it('normalizesProviderAndProtocolCasing', 0, () => {
      const result = AgentModelConfigLogic.migrate(
        raw('OpenAI', 'OPENAI-RESPONSES', 'https://api.openai.com/v1', 'gpt-test'),
      );
      expect(result.config.provider).assertEqual('openai');
      expect(result.config.api).assertEqual('openai-responses');
      expect(result.changed).assertTrue();
    });

    it('repairsMissingOrUnsupportedProtocols', 0, () => {
      const missing = AgentModelConfigLogic.migrate(raw('openai', '', 'https://api.openai.com/v1', 'gpt-test'));
      expect(missing.config.api).assertEqual('openai-responses');

      const unsupported = AgentModelConfigLogic.migrate(
        raw('openai', 'openai-completions', 'https://api.openai.com/v1', 'gpt-test'),
      );
      expect(unsupported.config.api).assertEqual('openai-responses');
      expect(unsupported.changed).assertTrue();

      const missingUrl = AgentModelConfigLogic.migrate(
        raw('deepseek', 'openai-completions', '', 'deepseek-chat'),
      );
      expect(missingUrl.config.baseUrl).assertEqual('https://api.deepseek.com');
    });

    it('fallsBackToMediumThinking', 0, () => {
      const invalid = AgentModelConfigLogic.migrate(
        raw('opencode-go', 'openai-completions', OPENCODE_URL, DEFAULT_MODEL, 'opencode-go', 'extreme'),
      );
      expect(invalid.config.thinkingLevel).assertEqual('medium');

      const valid = AgentModelConfigLogic.migrate(
        raw('opencode-go', 'openai-completions', OPENCODE_URL, DEFAULT_MODEL, 'opencode-go', 'high'),
      );
      expect(valid.config.thinkingLevel).assertEqual('high');
      expect(valid.changed).assertFalse();
    });

    it('keepsBlankKeyOnlyForTheBoundProvider', 0, () => {
      const same = AgentModelConfigLogic.resolveKey('stored-key', 'opencode-go', 'opencode-go', '');
      expect(same.error).assertEqual('');
      expect(same.key).assertEqual('stored-key');
      expect(same.persist).assertFalse();

      const switched = AgentModelConfigLogic.resolveKey('stored-key', 'opencode-go', 'deepseek', '');
      expect(switched.error.length > 0).assertTrue();
      expect(switched.key).assertEqual('');
      expect(switched.persist).assertFalse();

      const rebound = AgentModelConfigLogic.resolveKey('stored-key', 'opencode-go', 'deepseek', ' new-key ');
      expect(rebound.error).assertEqual('');
      expect(rebound.key).assertEqual('new-key');
      expect(rebound.keyProvider).assertEqual('deepseek');
      expect(rebound.persist).assertTrue();

      const none = AgentModelConfigLogic.resolveKey('', '', 'deepseek', '   ');
      expect(none.error.length > 0).assertTrue();
    });

    it('normalizesCustomModels', 0, () => {
      const list: AgentCustomModel[] = [
        new AgentCustomModel('unknown-provider', 'openai-completions', ' model-a ', ' Name A '),
        new AgentCustomModel('opencode-go', 'not-a-protocol', 'model-b', ''),
        new AgentCustomModel('opencode-go', 'openai-completions', 'model-c', ''),
        new AgentCustomModel('opencode-go', 'openai-completions', 'model-c', 'Duplicate'),
        new AgentCustomModel('', 'openai-completions', 'model-d', ''),
      ];
      const normalized = AgentModelConfigLogic.normalizeCustomModels(list);
      expect(normalized.length).assertEqual(2);
      expect(normalized[0].provider).assertEqual('custom');
      expect(normalized[0].id).assertEqual('model-a');
      expect(normalized[0].name).assertEqual('Name A');
      expect(normalized[1].id).assertEqual('model-c');
      expect(normalized[1].displayName()).assertEqual('model-c');
    });

    it('validatesBaseUrl', 0, () => {
      expect(AgentModelConfigLogic.validateBaseUrl('')).assertEqual('API 地址不能为空');
      expect(AgentModelConfigLogic.validateBaseUrl('api.example.com')).assertEqual('API 地址必须以 http:// 或 https:// 开头');
      expect(AgentModelConfigLogic.validateBaseUrl(' https://api.example.com/v1 ')).assertEqual('');
      expect(AgentModelConfigLogic.validateBaseUrl('http://127.0.0.1:8080')).assertEqual('');
    });

    it('buildsDraftWithKeyBinding', 0, () => {
      const config = new AgentStoredConfig(
        'opencode-go', 'openai-completions', OPENCODE_URL, DEFAULT_MODEL,
        'opencode-go', 'medium', [],
      );
      const draft: AgentSettingsDraft = AgentModelConfigLogic.draft(config, true, ['task_list'], '');
      expect(draft.hasApiKey).assertTrue();
      expect(draft.keyMatchesProvider()).assertTrue();
      expect(draft.enabledTools.length).assertEqual(1);
      expect(draft.thinkingLevel).assertEqual('medium');

      const mismatched = new AgentStoredConfig(
        'deepseek', 'openai-completions', 'https://api.deepseek.com', 'deepseek-chat',
        'opencode-go', 'medium', [],
      );
      const switched = AgentModelConfigLogic.draft(mismatched, true, [], '');
      expect(switched.hasApiKey).assertFalse();
      expect(switched.keyMatchesProvider()).assertFalse();
      expect(switched.keyProvider).assertEqual('opencode-go');
    });
  });
}

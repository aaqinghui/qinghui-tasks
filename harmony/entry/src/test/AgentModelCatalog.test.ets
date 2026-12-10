import { describe, expect, it } from '@ohos/hypium';
import { AgentApis, AgentModelCatalog, AgentModelInfo, AgentThinkingLevels } from '../main/ets/agent/AgentModelCatalog';

const CATALOG_JSON: string = '{"type":"agentModels","v":1,' +
  '"providers":[' +
  '{"id":"opencode-go","name":"OpenCode Go",' +
  '"baseUrls":{"openai-completions":"https://opencode.ai/inference/go/openai/v1",' +
  '"anthropic-messages":"https://opencode.ai/inference/go/anthropic"},' +
  '"apis":["openai-completions","anthropic-messages"],' +
  '"models":[' +
  '{"id":"deepseek-v4.1-flash","name":"DeepSeek V4.1 Flash","api":"openai-completions",' +
  '"reasoning":true,"thinkingLevels":["off","low","high","max"],' +
  '"contextWindow":1000000,"maxTokens":384000},' +
  '{"id":"deepseek-v4-pro","name":"DeepSeek V4 Pro","api":"openai-completions",' +
  '"reasoning":true,"thinkingLevels":["off","medium","max"],' +
  '"contextWindow":1000000,"maxTokens":384000},' +
  '{"id":"claude-sonnet","name":"Claude Sonnet","api":"anthropic-messages",' +
  '"reasoning":true,"thinkingLevels":["off","high"],' +
  '"contextWindow":200000,"maxTokens":64000}]},' +
  '{"id":"deepseek","name":"DeepSeek","apis":["openai-completions"],' +
  '"models":[{"id":"deepseek-chat","name":"DeepSeek Chat","api":"openai-completions",' +
  '"reasoning":false,"contextWindow":128000,"maxTokens":8192}]}],' +
  '"customModels":[' +
  '{"provider":"opencode-go","api":"openai-completions","id":"my-model","name":"My Model"},' +
  '{"provider":"opencode-go","api":"openai-completions","id":"deepseek-v4.1-flash","name":"Duplicate"}' +
  ']}';

export default function agentModelCatalogTest() {
  describe('AgentModelCatalog', () => {
    it('parsesProvidersAndModels', 0, () => {
      const catalog = AgentModelCatalog.parse(CATALOG_JSON);
      expect(catalog.providers().length).assertEqual(2);
      expect(catalog.provider('opencode-go') === undefined).assertFalse();
      expect(catalog.providerName('opencode-go')).assertEqual('OpenCode Go');
      expect(catalog.providerApis('opencode-go').length).assertEqual(2);
      expect(catalog.providerApis('custom').length).assertEqual(4);
      expect(catalog.defaultBaseUrl('opencode-go', 'anthropic-messages'))
        .assertEqual('https://opencode.ai/inference/go/anthropic');
    });

    it('normalizesProviderAndProtocolCasing', 0, () => {
      const catalog = AgentModelCatalog.parse(CATALOG_JSON);
      expect(catalog.models(' OpenCode-Go ', 'OpenAI-Completions').length).assertEqual(3);
      expect(catalog.provider('OPENCODE-GO') === undefined).assertFalse();
      expect(catalog.providerName('OpenCode-Go')).assertEqual('OpenCode Go');
      expect(catalog.defaultBaseUrl('OPENCODE-GO', 'ANTHROPIC-MESSAGES'))
        .assertEqual('https://opencode.ai/inference/go/anthropic');
    });

    it('filtersModelsByProtocol', 0, () => {
      const catalog = AgentModelCatalog.parse(CATALOG_JSON);
      const completions = catalog.models('opencode-go', 'openai-completions');
      expect(completions.length).assertEqual(3);
      expect(completions[0].id).assertEqual('deepseek-v4.1-flash');
      expect(completions[2].id).assertEqual('my-model');
      expect(completions[2].custom).assertTrue();
      expect(catalog.models('opencode-go', 'anthropic-messages').length).assertEqual(1);
      expect(catalog.models('deepseek', 'openai-completions').length).assertEqual(1);
      expect(catalog.models('deepseek', 'anthropic-messages').length).assertEqual(0);
    });

    it('findsModelsById', 0, () => {
      const catalog = AgentModelCatalog.parse(CATALOG_JSON);
      const model = catalog.find('opencode-go', 'openai-completions', 'deepseek-v4-pro');
      expect(model === undefined).assertFalse();
      if (model !== undefined) {
        expect(model.name).assertEqual('DeepSeek V4 Pro');
        expect(model.reasoning).assertTrue();
        expect(model.contextWindow).assertEqual(1000000);
        expect(model.thinkingLevels.join(',')).assertEqual('off,medium,max');
      }
      expect(catalog.find('opencode-go', 'openai-completions', 'missing') === undefined).assertTrue();
    });

    it('searchesByIdAndNameCaseInsensitively', 0, () => {
      const catalog = AgentModelCatalog.parse(CATALOG_JSON);
      expect(catalog.search('opencode-go', 'openai-completions', 'DEEPSEEK').length).assertEqual(2);
      expect(catalog.search('opencode-go', 'openai-completions', 'v4 pro').length).assertEqual(1);
      expect(catalog.search('opencode-go', 'openai-completions', '  my model  ').length).assertEqual(1);
      expect(catalog.search('opencode-go', 'openai-completions', '  ').length).assertEqual(3);
      expect(catalog.search('opencode-go', 'openai-completions', 'nothing').length).assertEqual(0);
    });

    it('keepsCustomModelsAndAvoidsDuplicateRows', 0, () => {
      const catalog = AgentModelCatalog.parse(CATALOG_JSON);
      expect(catalog.customModels().length).assertEqual(2);
      const models = catalog.models('opencode-go', 'openai-completions');
      const flashRows = models.filter((item: AgentModelInfo) => item.id === 'deepseek-v4.1-flash');
      expect(flashRows.length).assertEqual(1);
    });

    it('fallsBackToOfflineProvidersForMissingEntries', 0, () => {
      const catalog = AgentModelCatalog.parse(CATALOG_JSON);
      const google = catalog.provider('google');
      expect(google === undefined).assertFalse();
      if (google !== undefined) {
        expect(google.name).assertEqual('Google');
        expect(google.models.length).assertEqual(0);
      }
      expect(catalog.providerName('custom')).assertEqual('自定义');
      expect(catalog.providerName('mystery')).assertEqual('mystery');
      expect(catalog.providerApis('deepseek').join(',')).assertEqual('openai-completions');
    });

    it('returnsEmptyCatalogForInvalidJson', 0, () => {
      const catalog = AgentModelCatalog.parse('not json');
      expect(catalog.providers().length).assertEqual(0);
      expect(catalog.models('opencode-go', 'openai-completions').length).assertEqual(0);
      expect(catalog.customModels().length).assertEqual(0);
      expect(catalog.provider('opencode-go') === undefined).assertFalse();

      const empty = AgentModelCatalog.parse('');
      expect(empty.providers().length).assertEqual(0);
    });

    it('clampsThinkingLevelsInOrder', 0, () => {
      expect(AgentModelCatalog.clampThinking('max', ['off', 'low', 'high'])).assertEqual('high');
      expect(AgentModelCatalog.clampThinking('minimal', ['off', 'low', 'high'])).assertEqual('low');
      expect(AgentModelCatalog.clampThinking('xhigh', ['off', 'low', 'high', 'max'])).assertEqual('max');
      expect(AgentModelCatalog.clampThinking('medium', AgentThinkingLevels.all())).assertEqual('medium');
      expect(AgentModelCatalog.clampThinking('medium', [])).assertEqual('medium');
      expect(AgentModelCatalog.clampThinking('high', [])).assertEqual('high');
      expect(AgentModelCatalog.clampThinking('weird', ['off', 'medium', 'max'])).assertEqual('off');
      expect(AgentModelCatalog.clampThinking('low', ['off', 'low', 'low', 'max'])).assertEqual('low');
      expect(AgentModelCatalog.clampThinking('off', ['low', 'high'])).assertEqual('low');
      expect(AgentModelCatalog.clampThinking('max', [' LOW ', 'high'])).assertEqual('high');
    });

    it('exposesProtocolShortNames', 0, () => {
      expect(AgentApis.shortName(AgentApis.OPENAI_COMPLETIONS)).assertEqual('Completions');
      expect(AgentApis.shortName(AgentApis.OPENAI_RESPONSES)).assertEqual('Responses');
      expect(AgentApis.shortName(AgentApis.ANTHROPIC_MESSAGES)).assertEqual('Messages');
      expect(AgentApis.shortName(AgentApis.GOOGLE_GENERATIVE_AI)).assertEqual('Gemini');
      expect(AgentApis.shortName('other')).assertEqual('other');
    });
  });
}

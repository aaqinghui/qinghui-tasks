import { describe, expect, it } from '@ohos/hypium';
import { AgentPromptTemplate, AgentToolCatalog } from '../main/ets/agent/AgentSettingsModels';

export default function agentSettingsModelsTest() {
  describe('AgentSettingsModels', () => {
    it('acceptsKnownPromptVariables', 0, () => {
      expect(AgentPromptTemplate.validate('{{time}} {{date}} {{datetime}}')).assertEqual('');
      expect(AgentPromptTemplate.validate('{{ time }}')).assertEqual('');
      expect(AgentPromptTemplate.validate('')).assertEqual('');
    });

    it('rejectsUnknownPromptVariables', 0, () => {
      expect(AgentPromptTemplate.validate('{{time}} {{foo}}')).assertEqual('未知变量：{{foo}}');
      expect(AgentPromptTemplate.validate('{{时间}}').length > 0).assertTrue();
      expect(AgentPromptTemplate.validate('{{}}').length > 0).assertTrue();
    });

    it('rejectsUnclosedPromptVariable', 0, () => {
      expect(AgentPromptTemplate.validate('时间 {{time')).assertEqual('变量缺少结束的 }}');
      expect(AgentPromptTemplate.validate('前缀 {{oops 现在 {{time}}').length > 0).assertTrue();
    });

    it('enforcesPromptLengthLimit', 0, () => {
      let long: string = '';
      for (let index = 0; index <= AgentPromptTemplate.MAX_LENGTH; index += 1) {
        long += '字';
      }
      expect(AgentPromptTemplate.validate(long).length > 0).assertTrue();
    });

    it('exposesEightToolsAndWriteFlags', 0, () => {
      expect(AgentToolCatalog.names().length).assertEqual(8);
      expect(AgentToolCatalog.isWrite('task_create')).assertTrue();
      expect(AgentToolCatalog.isWrite('task_delete')).assertTrue();
      expect(AgentToolCatalog.isWrite('task_list')).assertFalse();
      expect(AgentToolCatalog.isKnown('task_archive')).assertFalse();
    });

    it('distinguishesMissingAndEmptyEnabledTools', 0, () => {
      expect(AgentToolCatalog.parseEnabled('', false).length).assertEqual(8);
      expect(AgentToolCatalog.parseEnabled('', true).length).assertEqual(0);
      expect(AgentToolCatalog.parseEnabled('[]', true).length).assertEqual(0);
      expect(AgentToolCatalog.parseEnabled('["task_list","task_get","unknown"]', true).join(','))
        .assertEqual('task_list,task_get');
      expect(AgentToolCatalog.parseEnabled('task_list, task_get, unknown', true).join(','))
        .assertEqual('task_list,task_get');
    });
  });
}

import { describe, expect, it } from '@ohos/hypium';
import { AgentPromptTemplate, AgentToolCatalog } from '../main/ets/agent/AgentSettingsModels';

export default function agentSettingsModelsTest() {
  describe('AgentSettingsModels', () => {
    it('acceptsKnownPromptVariables', 0, () => {
      expect(AgentPromptTemplate.validate('{{time}} {{date}} {{datetime}}')).assertEqual('');
      expect(AgentPromptTemplate.validate('')).assertEqual('');
    });

    it('rejectsUnknownPromptVariables', 0, () => {
      expect(AgentPromptTemplate.validate('{{time}} {{foo}}')).assertEqual('未知变量：{{foo}}');
    });

    it('rejectsUnclosedPromptVariable', 0, () => {
      expect(AgentPromptTemplate.validate('时间 {{time')).assertEqual('变量缺少结束的 }}');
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
  });
}

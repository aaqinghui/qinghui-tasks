export class AgentToolInfo {
  name: string;
  label: string;
  description: string;
  write: boolean;

  constructor(name: string, label: string, description: string, write: boolean) {
    this.name = name;
    this.label = label;
    this.description = description;
    this.write = write;
  }
}

export class AgentToolCatalog {
  static tools(): AgentToolInfo[] {
    return [
      new AgentToolInfo('metadata_list', '读取清单与分类', '读取清单、分类、标签和筛选器。', false),
      new AgentToolInfo('task_list', '查询任务', '按日期、清单或关键词查询任务。', false),
      new AgentToolInfo('task_get', '查看任务详情', '按任务 ID 读取完整任务。', false),
      new AgentToolInfo('task_create', '创建任务', '创建任务，执行前需要你确认。', true),
      new AgentToolInfo('task_update', '修改任务', '修改任务字段，执行前需要你确认。', true),
      new AgentToolInfo('task_complete', '完成或恢复任务', '完成或恢复任务，执行前需要你确认。', true),
      new AgentToolInfo('task_move', '移动任务', '把任务移到另一个清单，执行前需要你确认。', true),
      new AgentToolInfo('task_delete', '删除任务', '把任务移到最近删除，执行前需要你二次确认。', true),
    ];
  }

  static names(): string[] {
    return AgentToolCatalog.tools().map((tool: AgentToolInfo) => tool.name);
  }

  static isKnown(name: string): boolean {
    return AgentToolCatalog.names().indexOf(name) >= 0;
  }

  static isWrite(name: string): boolean {
    const tool = AgentToolCatalog.tools().find((item: AgentToolInfo) => item.name === name);
    return tool !== undefined && tool.write;
  }
}

export class AgentPromptVariable {
  name: string;
  description: string;

  constructor(name: string, description: string) {
    this.name = name;
    this.description = description;
  }
}

export class AgentPromptTemplate {
  static readonly MAX_LENGTH: number = 2000;

  static variables(): AgentPromptVariable[] {
    return [
      new AgentPromptVariable('time', '当前时间，例如 14:30'),
      new AgentPromptVariable('date', '今天日期，例如 2026-12-08'),
      new AgentPromptVariable('datetime', '日期和时间'),
      new AgentPromptVariable('timezone', 'IANA 时区，例如 Asia/Shanghai'),
      new AgentPromptVariable('weekday', '星期，例如 星期二'),
    ];
  }

  static unknownVariables(template: string): string[] {
    const known: string[] = AgentPromptTemplate.variables().map((item: AgentPromptVariable) => item.name);
    const unknown: string[] = [];
    const pattern: RegExp = /\{\{\s*([a-zA-Z][a-zA-Z0-9_]*)\s*\}\}/g;
    let match: RegExpExecArray | null = pattern.exec(template);
    while (match !== null) {
      const name = match[1];
      if (known.indexOf(name) < 0 && unknown.indexOf(name) < 0) {
        unknown.push(name);
      }
      match = pattern.exec(template);
    }
    return unknown;
  }

  /** Returns a user-facing error, or '' when the template is valid. */
  static validate(template: string): string {
    if (template.length > AgentPromptTemplate.MAX_LENGTH) {
      return `提示词不能超过 ${AgentPromptTemplate.MAX_LENGTH} 个字符`;
    }
    const unknown = AgentPromptTemplate.unknownVariables(template);
    if (unknown.length > 0) {
      return `未知变量：${unknown.map((name: string) => `{{${name}}}`).join('、')}`;
    }
    const open = template.lastIndexOf('{{');
    if (open >= 0 && template.indexOf('}}', open + 2) < 0) {
      return '变量缺少结束的 }}';
    }
    return '';
  }
}

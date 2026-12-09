export class AgentToolInfo {
  name: string;
  label: string;
  description: string;
  write: boolean;
  /** Catalog revision that introduced the tool; used to default new read tools on upgrade. */
  sinceVersion: number;

  constructor(name: string, label: string, description: string, write: boolean, sinceVersion: number = 0) {
    this.name = name;
    this.label = label;
    this.description = description;
    this.write = write;
    this.sinceVersion = sinceVersion;
  }
}

export class AgentToolCatalog {
  /** Bump when adding a tool so existing explicit tool selections gain it once. */
  static version(): number {
    return 1;
  }

  static tools(): AgentToolInfo[] {
    return [
      new AgentToolInfo('current_time', '获取当前时间', '读取当前日期、时间、星期和时区。', false, 1),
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

  /** Tools introduced after the stored catalog version; old selections keep their choices. */
  static introducedAfter(version: number): string[] {
    return AgentToolCatalog.tools()
      .filter((tool: AgentToolInfo) => tool.sinceVersion > version)
      .map((tool: AgentToolInfo) => tool.name);
  }

  /**
   * Existing installs saved only the tools known at the time. Add tools introduced since
   * then once; after the store records version(), an explicit off choice stays off.
   * An explicit all-off selection (present but empty) stays empty; only a missing key
   * defaults to all tools.
   */
  static upgradeEnabled(parsed: string[], storedVersion: number, addNewTools: boolean = true): string[] {
    if (!addNewTools || storedVersion >= AgentToolCatalog.version()) {
      return parsed;
    }
    const upgraded = parsed.slice();
    for (const name of AgentToolCatalog.introducedAfter(storedVersion)) {
      if (upgraded.indexOf(name) < 0) {
        upgraded.push(name);
      }
    }
    return upgraded;
  }

  /**
   * A missing key keeps every tool enabled; an explicit empty value disables all.
   * The comma fallback reads configurations written before the JSON array format.
   */
  static parseEnabled(raw: string, present: boolean): string[] {
    if (!present) {
      return AgentToolCatalog.names();
    }
    if (raw.trim().length === 0) {
      return [];
    }
    try {
      const parsed = JSON.parse(raw) as string[];
      return AgentToolCatalog.names().filter((name: string) => parsed.indexOf(name) >= 0);
    } catch (_) {
      const selected: string[] = raw.split(',').map((name: string) => name.trim());
      return AgentToolCatalog.names().filter((name: string) => selected.indexOf(name) >= 0);
    }
  }
}

export class AgentCustomModel {
  provider: string;
  api: string;
  id: string;
  name: string;

  constructor(provider: string, api: string, id: string, name: string = '') {
    this.provider = provider;
    this.api = api;
    this.id = id;
    this.name = name;
  }

  displayName(): string {
    return this.name.length > 0 ? this.name : this.id;
  }

  static key(provider: string, api: string, id: string): string {
    return `${provider}|${api}|${id}`;
  }
}

/**
 * Editable snapshot of the assistant settings form. `hasApiKey` reports a stored key for the
 * saved provider; `keyProvider` lets the page tell whether a key survives a provider switch.
 */
export class AgentSettingsDraft {
  provider: string;
  api: string;
  baseUrl: string;
  model: string;
  hasApiKey: boolean;
  keyProvider: string;
  thinkingLevel: string;
  customModels: AgentCustomModel[];
  enabledTools: string[];
  promptTemplate: string;

  constructor(
    provider: string,
    api: string,
    baseUrl: string,
    model: string,
    hasApiKey: boolean,
    keyProvider: string,
    thinkingLevel: string,
    customModels: AgentCustomModel[],
    enabledTools: string[],
    promptTemplate: string,
  ) {
    this.provider = provider;
    this.api = api;
    this.baseUrl = baseUrl;
    this.model = model;
    this.hasApiKey = hasApiKey;
    this.keyProvider = keyProvider;
    this.thinkingLevel = thinkingLevel;
    this.customModels = customModels;
    this.enabledTools = enabledTools;
    this.promptTemplate = promptTemplate;
  }

  keyMatchesProvider(): boolean {
    return this.hasApiKey && this.keyProvider === this.provider;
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

/** Mirrors tools/agent-runtime/src/instructions.mjs; keep variables and messages in sync. */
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
    let index = template.indexOf('{{');
    while (index >= 0) {
      const close = template.indexOf('}}', index + 2);
      if (close < 0) {
        break;
      }
      const name = template.substring(index + 2, close).trim();
      if (known.indexOf(name) < 0 && unknown.indexOf(name) < 0) {
        unknown.push(name);
      }
      index = template.indexOf('{{', close + 2);
    }
    return unknown;
  }

  /** Returns a user-facing error, or '' when the template is valid. */
  static validate(template: string): string {
    if (template.length > AgentPromptTemplate.MAX_LENGTH) {
      return `提示词不能超过 ${AgentPromptTemplate.MAX_LENGTH} 个字符`;
    }
    const known: string[] = AgentPromptTemplate.variables().map((item: AgentPromptVariable) => item.name);
    let index = template.indexOf('{{');
    while (index >= 0) {
      const close = template.indexOf('}}', index + 2);
      if (close < 0) {
        return '变量缺少结束的 }}';
      }
      const name = template.substring(index + 2, close).trim();
      if (known.indexOf(name) < 0) {
        return `未知变量：{{${name}}}`;
      }
      index = template.indexOf('{{', close + 2);
    }
    return '';
  }
}

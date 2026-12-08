export class AgentPrompt {
  id: string;
  label: string;
  content: string;
  createdAt: number;
  updatedAt: number;

  constructor(id: string, label: string, content: string, createdAt: number, updatedAt: number) {
    this.id = id;
    this.label = label;
    this.content = content;
    this.createdAt = createdAt;
    this.updatedAt = updatedAt;
  }
}

export class AgentPromptSeed {
  label: string;
  content: string;

  constructor(label: string, content: string) {
    this.label = label;
    this.content = content;
  }
}

export class AgentPromptSeedResult {
  prompts: AgentPrompt[];
  seeded: boolean;
  changed: boolean;

  constructor(prompts: AgentPrompt[], seeded: boolean, changed: boolean) {
    this.prompts = prompts;
    this.seeded = seeded;
    this.changed = changed;
  }
}

/** Pure prompt-library rules; the Preferences wrapper lives in AgentPromptStore. */
export class AgentPromptLibrary {
  static readonly MAX_LABEL_LENGTH: number = 20;
  static readonly MAX_CONTENT_LENGTH: number = 2000;

  static defaults(): AgentPromptSeed[] {
    return [
      new AgentPromptSeed('交周报', '明天下午三点提醒我交周报'),
      new AgentPromptSeed('本周未完成', '这周还有哪些没完成的任务'),
      new AgentPromptSeed('移动任务', '把「整理书桌」移到生活清单'),
    ];
  }

  /** Fixed ids keep the first-run seeds stable across launches. */
  static seed(now: number): AgentPrompt[] {
    const seeds = AgentPromptLibrary.defaults();
    const ids: string[] = ['seed-weekly-report', 'seed-week-incomplete', 'seed-move-task'];
    const result: AgentPrompt[] = [];
    for (let index = 0; index < seeds.length; index += 1) {
      result.push(new AgentPrompt(ids[index], seeds[index].label, seeds[index].content, now, now));
    }
    return result;
  }

  static parse(raw: string): AgentPrompt[] {
    if (raw.trim().length === 0) {
      return [];
    }
    let rawValue: Object;
    try {
      rawValue = JSON.parse(raw) as Object;
    } catch (_) {
      return [];
    }
    if (!rawValue || !Array.isArray(rawValue)) {
      return [];
    }
    const items: Object[] = rawValue as Object[];
    const result: AgentPrompt[] = [];
    const seen: string[] = [];
    for (const candidate of items) {
      if (!candidate || Array.isArray(candidate) || typeof candidate !== 'object') {
        continue;
      }
      const item = candidate as Record<string, Object>;
      const id = typeof item['id'] === 'string' ? item['id'] as string : '';
      const label = typeof item['label'] === 'string' ? item['label'] as string : '';
      const content = typeof item['content'] === 'string' ? item['content'] as string : '';
      if (id.length === 0 || label.length === 0 || content.length === 0) {
        continue;
      }
      if (seen.indexOf(id) >= 0) {
        continue;
      }
      seen.push(id);
      const createdAt = typeof item['createdAt'] === 'number' ? item['createdAt'] as number : 0;
      const updatedAt = typeof item['updatedAt'] === 'number' ? item['updatedAt'] as number : createdAt;
      result.push(new AgentPrompt(id, label, content, createdAt, updatedAt));
    }
    return result;
  }

  static serialize(list: AgentPrompt[]): string {
    return JSON.stringify(list);
  }

  /** First access seeds the three defaults; after that an intentionally empty library stays empty. */
  static ensureSeeded(list: AgentPrompt[], seeded: boolean, now: number): AgentPromptSeedResult {
    if (seeded) {
      return new AgentPromptSeedResult(list, true, false);
    }
    const prompts = list.length === 0 ? AgentPromptLibrary.seed(now) : list;
    return new AgentPromptSeedResult(prompts, true, true);
  }

  /** Returns a user-facing error, or '' when the prompt is valid. */
  static validate(label: string, content: string): string {
    const trimmedLabel = label.trim();
    if (trimmedLabel.length === 0) {
      return '标签不能为空';
    }
    if (trimmedLabel.length > AgentPromptLibrary.MAX_LABEL_LENGTH) {
      return `标签不能超过 ${AgentPromptLibrary.MAX_LABEL_LENGTH} 个字符`;
    }
    const trimmedContent = content.trim();
    if (trimmedContent.length === 0) {
      return '内容不能为空';
    }
    if (trimmedContent.length > AgentPromptLibrary.MAX_CONTENT_LENGTH) {
      return `内容不能超过 ${AgentPromptLibrary.MAX_CONTENT_LENGTH} 个字符`;
    }
    return '';
  }

  static add(list: AgentPrompt[], label: string, content: string, id: string, now: number): AgentPrompt[] {
    const next = list.slice();
    next.push(new AgentPrompt(id, label.trim(), content.trim(), now, now));
    return next;
  }

  static update(
    list: AgentPrompt[],
    id: string,
    label: string,
    content: string,
    now: number,
  ): AgentPrompt[] {
    return list.map((item: AgentPrompt) => {
      if (item.id !== id) {
        return item;
      }
      return new AgentPrompt(item.id, label.trim(), content.trim(), item.createdAt,
        Math.max(now, item.updatedAt));
    });
  }

  static delete(list: AgentPrompt[], id: string): AgentPrompt[] {
    return list.filter((item: AgentPrompt) => item.id !== id);
  }

  static find(list: AgentPrompt[], id: string): AgentPrompt | undefined {
    return list.find((item: AgentPrompt) => item.id === id);
  }
}

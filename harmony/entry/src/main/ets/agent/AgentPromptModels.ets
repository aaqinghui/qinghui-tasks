import { QhControlPolicy } from '../interaction/QhControlPolicy';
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
  static readonly MAX_LABEL_LENGTH: number = QhControlPolicy.agentPromptLabelMax;
  static readonly MAX_CONTENT_LENGTH: number = QhControlPolicy.agentPromptMaxLength;

  /** Universal starting prompts; the same four ship on every platform. */
  static defaults(): AgentPromptSeed[] {
    return [
      new AgentPromptSeed('今天未完成', '今天还有哪些任务没完成？'),
      new AgentPromptSeed('规划今天', '帮我规划今天最重要的三件事'),
      new AgentPromptSeed('本周回顾', '这周完成了哪些任务？'),
      new AgentPromptSeed('添加提醒', '明天上午十点提醒我开会'),
    ];
  }

  /** Fixed ids keep the first-run seeds stable across launches. */
  static seedIds(): string[] {
    return [
      'seed-today-incomplete',
      'seed-plan-three',
      'seed-week-done',
      'seed-remind-meeting',
    ];
  }

  /** Ids seeded by releases before the universal set; only untouched rows are replaced. */
  static legacySeedIds(): string[] {
    return ['seed-weekly-report', 'seed-week-incomplete', 'seed-move-task'];
  }

  static legacyDefaults(): Map<string, string[]> {
    const seeds = new Map<string, string[]>();
    seeds.set('seed-weekly-report', ['交周报', '明天下午三点提醒我交周报']);
    seeds.set('seed-week-incomplete', ['本周未完成', '这周还有哪些没完成的任务']);
    seeds.set('seed-move-task', ['移动任务', '把「整理书桌」移到生活清单']);
    return seeds;
  }

  static seed(now: number): AgentPrompt[] {
    const seeds = AgentPromptLibrary.defaults();
    const ids = AgentPromptLibrary.seedIds();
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

  /**
   * First access seeds the universal defaults; after that an intentionally empty library stays
   * empty. A library seeded by an older build replaces only its old seed rows and keeps every
   * prompt the user wrote themselves.
   */
  static ensureSeeded(list: AgentPrompt[], seeded: boolean, now: number): AgentPromptSeedResult {
    if (seeded) {
      const legacy = AgentPromptLibrary.legacyDefaults();
      const untouched: string[] = [];
      for (const item of list) {
        const shipped = legacy.get(item.id);
        if (shipped !== undefined && shipped.length === 2 &&
          item.label === shipped[0] && item.content === shipped[1]) {
          untouched.push(item.id);
        }
      }
      if (untouched.length === 0) {
        return new AgentPromptSeedResult(list, true, false);
      }
      const currentIds = AgentPromptLibrary.seedIds();
      const custom = list.filter((item: AgentPrompt) =>
        untouched.indexOf(item.id) < 0 && currentIds.indexOf(item.id) < 0);
      return new AgentPromptSeedResult(AgentPromptLibrary.seed(now).concat(custom), true, true);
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

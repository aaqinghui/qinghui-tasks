import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import {
  AgentPrompt,
  AgentPromptLibrary,
  AgentPromptSeedResult,
} from './AgentPromptModels';

const STORE_NAME: string = 'agent_prompts';
const PREF_PROMPTS: string = 'prompts';
const PREF_SEEDED: string = 'seeded';

/**
 * Local prompt library. It never leaves the device and does not touch the task database or
 * the sync outbox. Pure parsing, seeding and validation live in AgentPromptLibrary.
 */
export class AgentPromptStore {
  private store: preferences.Preferences | undefined = undefined;

  async initialize(context: common.Context): Promise<void> {
    if (this.store !== undefined) {
      return;
    }
    this.store = preferences.getPreferencesSync(context, { name: STORE_NAME });
  }

  private requireStore(): preferences.Preferences {
    if (this.store === undefined) {
      throw new Error('提示词库尚未初始化');
    }
    return this.store;
  }

  private readSeeded(store: preferences.Preferences): boolean {
    return store.getSync(PREF_SEEDED, false) === true;
  }

  private write(list: AgentPrompt[]): void {
    const store = this.requireStore();
    store.putSync(PREF_PROMPTS, AgentPromptLibrary.serialize(list));
    store.putSync(PREF_SEEDED, true);
    store.flushSync();
  }

  list(): AgentPrompt[] {
    const store = this.requireStore();
    const raw = store.getSync(PREF_PROMPTS, '') as string;
    const parsed = AgentPromptLibrary.parse(typeof raw === 'string' ? raw : '');
    const result: AgentPromptSeedResult = AgentPromptLibrary.ensureSeeded(
      parsed,
      this.readSeeded(store),
      Date.now(),
    );
    if (result.changed) {
      this.write(result.prompts);
    }
    return result.prompts;
  }

  /** Returns the new prompt, or undefined when the label/content fail validation. */
  add(label: string, content: string): AgentPrompt | undefined {
    if (AgentPromptLibrary.validate(label, content).length > 0) {
      return undefined;
    }
    this.requireStore();
    const now = Date.now();
    const prompt = new AgentPrompt(
      util.generateRandomUUID(),
      label.trim(),
      content.trim(),
      now,
      now,
    );
    this.write(AgentPromptLibrary.add(this.list(), prompt.label, prompt.content, prompt.id, now));
    return prompt;
  }

  update(id: string, label: string, content: string): boolean {
    if (AgentPromptLibrary.validate(label, content).length > 0) {
      return false;
    }
    const existing = AgentPromptLibrary.find(this.list(), id);
    if (existing === undefined) {
      return false;
    }
    this.write(AgentPromptLibrary.update(this.list(), id, label, content, Date.now()));
    return true;
  }

  delete(id: string): boolean {
    const existing = AgentPromptLibrary.find(this.list(), id);
    if (existing === undefined) {
      return false;
    }
    this.write(AgentPromptLibrary.delete(this.list(), id));
    return true;
  }

  validate(label: string, content: string): string {
    return AgentPromptLibrary.validate(label, content);
  }
}

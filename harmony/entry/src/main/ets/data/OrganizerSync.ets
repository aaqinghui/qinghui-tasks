import { HttpSyncClient, HttpSyncError } from './HttpSyncClient';
import { DayPlanData, OrganizerKind, OrganizerPending, TagOrganizerData } from './OrganizerModels';
import { TaskRepository } from './TaskRepository';

export class OrganizerSync {
  private generation: number;
  supported: boolean = false;

  private repository: TaskRepository;
  private client: HttpSyncClient;
  private token: string;

  constructor(repository: TaskRepository, client: HttpSyncClient, token: string) {
    this.repository = repository;
    this.client = client;
    this.token = token;
    this.generation = repository.accountGeneration;
  }

  async pull(): Promise<number> {
    let cursor = await this.repository.organizationCursor();
    let changed = 0;
    for (let page = 0; page < 50; page += 1) {
      const result = await this.client.pullOrganizer(this.token, cursor);
      if (result === undefined) {
        break;
      }
      this.supported = true;
      changed += await this.repository.applyOrganizationPage(result.changes, result.nextCursor, this.generation);
      cursor = result.nextCursor;
      if (!result.hasMore) {
        break;
      }
    }
    return changed;
  }

  private async dependenciesReady(item: OrganizerPending, unsentProjects: Set<string>): Promise<boolean> {
    if (item.kind === OrganizerKind.tag) {
      return !unsentProjects.has((item.data as TagOrganizerData).projectId);
    }
    if (item.kind === OrganizerKind.boardColumns) {
      return !unsentProjects.has(item.id);
    }
    if (item.kind === OrganizerKind.dayPlan) {
      for (const reference of (item.data as DayPlanData).items) {
        const task = await this.repository.getTaskIncludingDeleted(reference.taskId);
        if (task === undefined || task.serverVersion <= 0) {
          return false;
        }
      }
    }
    return true;
  }

  async push(kinds: string[]): Promise<number> {
    const queue = await this.repository.pendingOrganization();
    const unsentProjects = pendingNewIds(queue, OrganizerKind.project);
    let pushed = 0;
    for (const kind of kinds) {
      if (kind !== OrganizerKind.project && !this.supported) {
        continue;
      }
      for (const item of queue) {
        if (item.kind !== kind || !await this.dependenciesReady(item, unsentProjects)) {
          continue;
        }
        const command = await this.repository.prepareOrganization(item.kind, item.id, this.generation);
        if (command === undefined) {
          continue;
        }
        try {
          const result = await this.client.writeOrganizer(this.token, command);
          await this.repository.settleOrganization(command, result.change, result.conflict, '', this.generation);
          if (!result.conflict) {
            pushed += 1;
            if (kind === OrganizerKind.project) {
              unsentProjects.delete(item.id);
            }
          }
        } catch (error) {
          const status = error instanceof HttpSyncError ? (error as HttpSyncError).status : 0;
          if (status === 400 || status === 404 || status === 409 || status === 422) {
            const message = status === 404 ? '服务器缺少此操作或关联条目' :
              (status === 409 ? '服务器拒绝了此写入，请检查名称或重试' : '服务器未接受此条目的内容');
            await this.repository.settleOrganization(command, undefined, false, message, this.generation);
          } else {
            throw error as Error;
          }
        }
      }
    }
    return pushed;
  }
}

export function pendingNewIds(items: OrganizerPending[], kind: string): Set<string> {
  return new Set<string>(items.filter((item: OrganizerPending) => item.kind === kind && item.version <= 0)
    .map((item: OrganizerPending) => item.id));
}

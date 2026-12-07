import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { webview } from '@kit.ArkWeb';
import { AgentApproval } from './AgentToolModels';
import { AgentToolExecutor } from './AgentToolExecutor';
import { executeToolJson } from './AgentToolBridge';
import { TaskRepositoryAgentToolStore } from './TaskRepositoryAgentToolStore';
import { TaskRepository } from '../data/TaskRepository';

const FIXED_ORIGIN = 'https://qinghui.local/';
const WRITE_TOOLS: string[] = [
  'task_create',
  'task_update',
  'task_complete',
  'task_move',
  'task_delete'
];

@ObservedV2
export class AgentRuntimeHost {
  private static instance: AgentRuntimeHost | undefined = undefined;

  @Trace ready: boolean = false;
  @Trace origin: string = '';
  @Trace indexedDb: boolean = false;
  @Trace error: string = '';
  @Trace lastEvent: string = '';
  @Trace webViewGeneration: number = 0;
  @Trace rendererRestarts: number = 0;

  controller: webview.WebviewController = new webview.WebviewController();
  private fixedOriginLoaded: boolean = false;
  private toolExecutor: AgentToolExecutor | undefined = undefined;
  private approvedOperations: Set<string> = new Set<string>();

  static shared(): AgentRuntimeHost {
    if (AgentRuntimeHost.instance === undefined) {
      AgentRuntimeHost.instance = new AgentRuntimeHost();
    }
    return AgentRuntimeHost.instance;
  }

  postMessage(message: string): void {
    this.onMessage(message);
  }

  onMessage(message: string): void {
    try {
      const parsed = JSON.parse(message) as Record<string, Object>;
      const type = String(parsed.type ?? '');
      if (type === 'ready') {
        this.ready = true;
        this.origin = String(parsed.origin ?? '');
        this.indexedDb = Boolean(parsed.indexedDb);
        this.lastEvent = 'runtime ready';
      } else if (type === 'error') {
        this.error = String(parsed.error ?? '');
        this.lastEvent = 'runtime error';
      } else {
        this.lastEvent = message;
      }
    } catch (error) {
      this.error = String(error);
      this.lastEvent = 'bridge parse error';
    }
  }

  onPageEnd(context: common.UIAbilityContext): void {
    this.initializeTools(context).catch((error: Error) => {
      this.error = `工具存储初始化失败：${String(error)}`;
    });
    if (!this.fixedOriginLoaded) {
      this.fixedOriginLoaded = true;
      this.loadFixedOrigin(context).catch((error: Error) => {
        this.error = String(error);
        this.lastEvent = 'fixed origin load failed';
      });
      return;
    }
    this.ready = true;
    this.webViewGeneration += 1;
    this.lastEvent = 'page finished';
  }

  private async loadFixedOrigin(context: common.UIAbilityContext): Promise<void> {
    const data = await context.resourceManager.getRawFileContent('agent/index.html');
    const html = util.TextDecoder.create('utf-8').decodeToString(data);
    this.controller.loadData(html, 'text/html', 'UTF-8', FIXED_ORIGIN, FIXED_ORIGIN);
  }

  prepareWebViewRebuild(): void {
    this.fixedOriginLoaded = false;
    this.ready = false;
    this.lastEvent = 'webview rebuilding';
  }

  async initializeTools(context: common.UIAbilityContext): Promise<void> {
    if (this.toolExecutor !== undefined) {
      return;
    }
    const repository = TaskRepository.shared();
    await repository.initialize(context);
    this.toolExecutor = new AgentToolExecutor(new TaskRepositoryAgentToolStore(repository));
  }

  approveOperation(operationId: string): void {
    if (operationId.length > 0) {
      this.approvedOperations.add(operationId);
    }
  }

  clearApproval(operationId: string): void {
    this.approvedOperations.delete(operationId);
  }

  callTool(name: string, argsJson: string, operationId: string): string {
    if (this.toolExecutor === undefined) {
      return JSON.stringify({
        ok: false,
        code: 'UNAVAILABLE',
        message: '工具执行器尚未初始化',
        data: null,
        details: null
      });
    }
    const write = WRITE_TOOLS.indexOf(name) >= 0;
    const approved = !write || this.approvedOperations.delete(operationId);
    const approval = approved ? AgentApproval.explicitConfirmed : AgentApproval.none;
    return executeToolJson(this.toolExecutor, name, argsJson, operationId, approval);
  }

  onRenderExited(): void {
    this.ready = false;
    this.rendererRestarts += 1;
    this.lastEvent = 'renderer exited';
    this.fixedOriginLoaded = false;
  }
}

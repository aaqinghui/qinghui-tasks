import { SyncAccount } from './HttpSyncModels';

/** Identity of the session a request used before it left the device. */
export class SessionOwner {
  readonly userId: string;
  readonly workspaceId: string;
  readonly serverUrl: string;
  readonly token: string;

  constructor(account: SyncAccount, serverUrl: string, token: string) {
    this.userId = account.userId;
    this.workspaceId = account.workspaceId;
    this.serverUrl = serverUrl;
    this.token = token;
  }

  matches(next: SessionOwner): boolean {
    return this.userId === next.userId && this.workspaceId === next.workspaceId &&
      this.serverUrl === next.serverUrl && this.token === next.token;
  }

  matchesRequest(serverUrl: string, token: string, workspaceId: string): boolean {
    return this.serverUrl === serverUrl && this.token === token && this.workspaceId === workspaceId;
  }
}

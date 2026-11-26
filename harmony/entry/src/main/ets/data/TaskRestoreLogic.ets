import { validOrganizerId } from './OrganizerModels';

export interface TaskRestoreIntent {
  mutationId: string;
  projectId: string;
  baseVersion: number;
  deletedAt: number;
}

export function readRestoreIntent(raw: string): TaskRestoreIntent | undefined {
  if (raw.length === 0) {
    return undefined;
  }
  try {
    const intent = JSON.parse(raw) as TaskRestoreIntent;
    if (intent !== null && typeof intent.mutationId === 'string' && intent.mutationId.length >= 8 &&
      validOrganizerId(intent.projectId) && Number.isSafeInteger(intent.baseVersion) && intent.baseVersion >= 0 &&
      Number.isFinite(intent.deletedAt) && intent.deletedAt >= 0) {
      return intent;
    }
  } catch (error) {
    return undefined;
  }
  return undefined;
}

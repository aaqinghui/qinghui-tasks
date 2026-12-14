import { HttpSyncClient } from './HttpSyncClient';
import { MetadataCategoryJson, MetadataResponseJson } from './HttpSyncModels';
import { CategoryOrganizerData } from './OrganizerModels';
import { remoteCategory } from './TaskHttpMapper';
import { TaskCategory } from './TaskModels';
import { TaskRepository } from './TaskRepository';

import { categoryNeedsUpload } from './CategoryMerge';

export async function syncCategories(repository: TaskRepository, client: HttpSyncClient, token: string,
  metadata: MetadataResponseJson, deviceId: string): Promise<number> {
  const generation = repository.accountGeneration;
  const records = new Map<string, MetadataCategoryJson>();
  for (const entry of (metadata.categories ?? []).concat(metadata.categoryTombstones ?? [])) {
    if (entry.id) { records.set(entry.id, entry); }
  }
  let pushed = 0;
  for (const local of await repository.getCategories(true)) {
    if (repository.accountGeneration !== generation) { return pushed; }
    const row = records.get(local.id);
    const remote = row === undefined ? undefined : remoteCategory(row);
    if (categoryNeedsUpload(local, remote)) {
      const data: CategoryOrganizerData = { name: local.name, color: local.color, icon: local.icon, deleted: local.deletedAt > 0 };
      const base = row?.version ?? 0;
      const receipt = await client.writeOrganizer(token, { kind: 'category', id: local.id, baseVersion: base,
        updatedAt: local.updatedAt, mutationId: `${deviceId}-${local.id}-${local.updatedAt}-${base}`.slice(-128), data: data });
      if (receipt.conflict) { throw new Error('分类已在其他设备修改，请重新同步。'); }
      if (repository.accountGeneration !== generation) { return pushed; }
      const echoed = receipt.change.entity;
      const accepted = new TaskCategory(local.id, local.name, local.color, local.icon, echoed.modifiedAt);
      accepted.deletedAt = data.deleted ? echoed.modifiedAt : 0;
      await repository.acknowledgeCategory(accepted, local.updatedAt);
      pushed++;
    } else if (remote !== undefined) {
      await repository.upsertSyncCategory(remote, local.updatedAt);
    }
    records.delete(local.id);
  }
  for (const row of records.values()) {
    if (repository.accountGeneration !== generation) { return pushed; }
    const remote = remoteCategory(row);
    if (remote !== undefined) { await repository.upsertSyncCategory(remote); }
  }
  return pushed;
}

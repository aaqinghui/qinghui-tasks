import { describe, expect, it } from '@ohos/hypium';
import { SessionOwner } from '../main/ets/data/SessionOwner';
import { SyncAccount } from '../main/ets/data/HttpSyncModels';

export default function sessionOwnerTest() {
  describe('SessionOwner', () => {
    const first = new SyncAccount('account-a', 'fixture-a@example.invalid', '甲', 'workspace-a');
    const second = new SyncAccount('account-b', 'fixture-b@example.invalid', '乙', 'workspace-b');
    const address = 'https://example.invalid/qinghui';
    it('rejects_a_late_response_after_switching_accounts', 0, () => {
      const old = new SessionOwner(first, address, 'old-fixture-token');
      expect(old.matches(new SessionOwner(second, address, 'new-fixture-token'))).assertFalse();
    });
    it('rejects_a_401_from_a_previous_login_to_the_same_account', 0, () => {
      const renewed = new SessionOwner(first, address, 'new-fixture-token');
      expect(renewed.matchesRequest(address, 'old-fixture-token', first.workspaceId)).assertFalse();
    });
    it('matches_only_the_origin_credential_and_workspace_used_by_the_request', 0, () => {
      const active = new SessionOwner(first, address, 'fixture-token');
      expect(active.matchesRequest(address, 'fixture-token', first.workspaceId)).assertTrue();
      expect(active.matchesRequest('https://another.example.invalid', 'fixture-token', first.workspaceId)).assertFalse();
      expect(active.matchesRequest(address, 'fixture-token', second.workspaceId)).assertFalse();
    });
  });
}

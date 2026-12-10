import { describe, expect, it } from '@ohos/hypium';
import { S3Preferences } from '../main/ets/data/S3Preferences';

export default function s3AutoSyncPreferenceTest() {
  describe('S3AutoSyncPreference', () => {
    it('defaultsToEnabledBeforeAnyStoredPreference', 0, async () => {
      const enabled = await S3Preferences.shared().getAutoSyncEnabled();
      expect(enabled).assertTrue();
    });

    it('reportsNoConfigBeforeConnectionIsSaved', 0, async () => {
      const config = await S3Preferences.shared().loadConfig();
      expect(config).assertUndefined();
    });
  });
}

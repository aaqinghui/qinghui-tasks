import { describe, expect, it } from '@ohos/hypium';
import {
  AutoSyncTarget,
  BackgroundPostRunAction,
  BackgroundSyncWorkSpec,
  autoSyncPreference,
  backgroundPostRunAction,
  backgroundRetriesImmediately,
  backgroundSyncDecision,
  backgroundSyncWorkSpec,
  backgroundWakeDecision,
  resolveAutoSyncTarget,
  BACKGROUND_SYNC_ABILITY_NAME,
  BACKGROUND_SYNC_MIN_CYCLE_MS,
  BACKGROUND_SYNC_NETWORK_ANY,
  BACKGROUND_SYNC_WORK_ID
} from '../main/ets/data/BackgroundSyncPolicy';

export default function backgroundSyncPolicyTest() {
  describe('BackgroundSyncPolicy', () => {
    it('usesStableWorkAndApi26RepeatFloor', 0, () => {
      const first = backgroundSyncWorkSpec();
      const second = backgroundSyncWorkSpec();
      expect(first.workId).assertEqual(BACKGROUND_SYNC_WORK_ID);
      expect(second.workId).assertEqual(first.workId);
      expect(first.abilityName).assertEqual(BACKGROUND_SYNC_ABILITY_NAME);
      expect(first.repeatCycleTime >= BACKGROUND_SYNC_MIN_CYCLE_MS).assertTrue();
      expect(first.repeatCycleTime).assertEqual(2 * 60 * 60 * 1000);
      expect(first.networkType).assertEqual(BACKGROUND_SYNC_NETWORK_ANY);
      expect(first.isRepeat).assertTrue();
      expect(first.isPersisted).assertTrue();
      expect(first.purpose).assertEqual('http_revision_sync_v1');
    });

    it('clampsUnsafeRepeatCycleToTwoHours', 0, () => {
      const spec = new BackgroundSyncWorkSpec(1, 'bundle', 'ability', 60000);
      expect(spec.repeatCycleTime).assertEqual(BACKGROUND_SYNC_MIN_CYCLE_MS);
      const longer = new BackgroundSyncWorkSpec(
        2,
        'bundle',
        'ability',
        BACKGROUND_SYNC_MIN_CYCLE_MS * 2
      );
      expect(longer.repeatCycleTime).assertEqual(BACKGROUND_SYNC_MIN_CYCLE_MS * 2);
    });

    it('registersOnlyForLoggedInAutoSyncWithSession', 0, () => {
      const eligible = backgroundSyncDecision(true, true, true, true);
      expect(eligible.shouldRegister).assertTrue();
      expect(eligible.shouldCancel).assertFalse();
      expect(eligible.target).assertEqual(AutoSyncTarget.http);

      const disabled = backgroundSyncDecision(false, true, true, true);
      expect(disabled.shouldRegister).assertFalse();
      expect(disabled.shouldCancel).assertTrue();
      expect(disabled.target).assertEqual(AutoSyncTarget.none);

      const loggedOut = backgroundSyncDecision(true, false, false, false);
      expect(loggedOut.shouldRegister).assertFalse();
      expect(loggedOut.shouldCancel).assertTrue();

      const missingSession = backgroundSyncDecision(true, true, true, false);
      expect(missingSession.shouldRegister).assertFalse();
      expect(missingSession.shouldCancel).assertTrue();
      expect(missingSession.reason).assertEqual('session-unavailable');
    });

    it('prefersHttpWhenBothTransportsAreEligible', 0, () => {
      const target = resolveAutoSyncTarget(true, true, true, true, true, true);
      expect(target).assertEqual(AutoSyncTarget.http);
      const decision = backgroundSyncDecision(true, true, true, true, true, true);
      expect(decision.shouldRegister).assertTrue();
      expect(decision.target).assertEqual(AutoSyncTarget.http);
      const wake = backgroundWakeDecision(true, true, true, true, true, true);
      expect(wake.shouldSync).assertTrue();
      expect(wake.target).assertEqual(AutoSyncTarget.http);
    });

    it('usesS3WhenLoggedOutAndS3AutoSyncIsOn', 0, () => {
      const decision = backgroundSyncDecision(true, false, false, false, true, true);
      expect(decision.shouldRegister).assertTrue();
      expect(decision.shouldCancel).assertFalse();
      expect(decision.target).assertEqual(AutoSyncTarget.s3);
      const wake = backgroundWakeDecision(true, false, false, false, true, true);
      expect(wake.shouldSync).assertTrue();
      expect(wake.shouldCancelWork).assertFalse();
      expect(wake.target).assertEqual(AutoSyncTarget.s3);
    });

    it('usesS3WhenHttpAutoSyncIsOff', 0, () => {
      const target = resolveAutoSyncTarget(false, true, true, true, true, true);
      expect(target).assertEqual(AutoSyncTarget.s3);
      expect(backgroundSyncDecision(false, true, true, true, true, true).target)
        .assertEqual(AutoSyncTarget.s3);
    });

    it('doesNotRunS3WhenUnconfiguredOrDisabled', 0, () => {
      expect(backgroundSyncDecision(true, false, false, false, false, true).target)
        .assertEqual(AutoSyncTarget.none);
      expect(backgroundSyncDecision(true, false, false, false, true, false).target)
        .assertEqual(AutoSyncTarget.none);
      const unconfigured = backgroundSyncDecision(false, false, false, false, false, false);
      expect(unconfigured.shouldRegister).assertFalse();
      expect(unconfigured.shouldCancel).assertTrue();
      expect(unconfigured.reason).assertEqual('auto-sync-disabled');
    });

    it('neverFallsBackToS3WhenLoggedInSessionIsMissing', 0, () => {
      const decision = backgroundSyncDecision(true, true, true, false, true, true);
      expect(decision.shouldRegister).assertFalse();
      expect(decision.shouldCancel).assertTrue();
      expect(decision.target).assertEqual(AutoSyncTarget.none);
      expect(decision.reason).assertEqual('session-unavailable');
    });

    it('defaultsS3AutoSyncToEnabledAndKeepsStoredValue', 0, () => {
      expect(autoSyncPreference(undefined)).assertTrue();
      expect(autoSyncPreference(true)).assertTrue();
      expect(autoSyncPreference(false)).assertFalse();
    });

    it('exitsWithoutNetworkWhenSessionIsMissing', 0, () => {
      const decision = backgroundWakeDecision(true, true, true, false);
      expect(decision.shouldSync).assertFalse();
      expect(decision.shouldCancelWork).assertTrue();
      expect(decision.reason).assertEqual('session-unavailable');
      const loggedOut = backgroundWakeDecision(true, false, false, false);
      expect(loggedOut.shouldSync).assertFalse();
      expect(loggedOut.reason).assertEqual('no-session');
    });

    it('cancelsOn401AndNeverRetriesImmediately', 0, () => {
      expect(backgroundPostRunAction('authRequired')).assertEqual(
        BackgroundPostRunAction.cancelWork
      );
      expect(backgroundPostRunAction('offline')).assertEqual(
        BackgroundPostRunAction.waitForSystem
      );
      expect(backgroundPostRunAction('failed')).assertEqual(
        BackgroundPostRunAction.waitForSystem
      );
      expect(backgroundPostRunAction('conflict')).assertEqual(
        BackgroundPostRunAction.waitForSystem
      );
      expect(backgroundPostRunAction('success')).assertEqual(
        BackgroundPostRunAction.waitForSystem
      );
      expect(backgroundRetriesImmediately('offline')).assertFalse();
      expect(backgroundRetriesImmediately('failed')).assertFalse();
    });
  });
}

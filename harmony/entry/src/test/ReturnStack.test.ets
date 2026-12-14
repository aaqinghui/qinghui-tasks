import { describe, expect, it } from '@ohos/hypium';
import { ChildNavigation, previousChildRoute } from '../main/ets/components/QhChildNavigation';

export default function returnStackTest() {
  describe('ReturnStack', () => {
    it('archiveKeepsItsRouteWhileTheEditorDismissesOneLayerAtATime', 0, () => {
      const shell = new ChildNavigation();
      shell.showRoute('settings', 1);
      shell.showRoute('completed', 2);
      expect(shell.route).assertEqual('completed');
      expect(shell.pathDepth).assertEqual(2);

      const editor = new ChildNavigation();
      const closed: string[] = [];
      const closeAdvanced = (): void => {
        closed.push('advanced');
        editor.removeLayer(closeAdvanced);
      };
      const closeSchedule = (): void => {
        closed.push('schedule');
        editor.removeLayer(closeSchedule);
      };
      editor.addLayer(closeAdvanced);
      editor.addLayer(closeSchedule);

      expect(editor.dismissLayer(editor.route)).assertTrue();
      expect(closed.join(',')).assertEqual('schedule');
      expect(shell.route).assertEqual('completed');
      expect(shell.pathDepth).assertEqual(2);

      expect(editor.dismissLayer(editor.route)).assertTrue();
      expect(closed.join(',')).assertEqual('schedule,advanced');
      expect(shell.route).assertEqual('completed');
      expect(shell.pathDepth).assertEqual(2);

      expect(editor.dismissLayer(editor.route)).assertFalse();
      expect(closed.join(',')).assertEqual('schedule,advanced');
    });

    it('poppingTheArchiveReturnsToSettingsAndThenToTheHomeRoute', 0, () => {
      const shell = new ChildNavigation();
      shell.showRoute('settings', 1);
      shell.showRoute('completed', 2);

      shell.closeCurrent(['settings', 'completed']);
      expect(shell.route).assertEqual('settings');
      expect(shell.pathDepth).assertEqual(1);
      expect(shell.drawerAvailable()).assertFalse();

      shell.closeCurrent(['settings']);
      expect(shell.route).assertEqual('');
      expect(shell.pathDepth).assertEqual(0);
      expect(shell.drawerAvailable()).assertTrue();
      expect(previousChildRoute(['settings', 'completed'])).assertEqual('settings');
      expect(previousChildRoute(['settings'])).assertEqual('');
    });

    it('dismissesOnlyTheLayerRegisteredForTheActiveRoute', 0, () => {
      const shell = new ChildNavigation();
      shell.showRoute('completed', 2);
      const closed: string[] = [];
      shell.addLayer(() => { closed.push('archive-sheet'); });

      expect(shell.dismissLayer('settings')).assertFalse();
      expect(closed.length).assertEqual(0);
      expect(shell.dismissLayer('completed')).assertTrue();
      expect(closed.join(',')).assertEqual('archive-sheet');
      expect(shell.route).assertEqual('completed');
    });
  });
}

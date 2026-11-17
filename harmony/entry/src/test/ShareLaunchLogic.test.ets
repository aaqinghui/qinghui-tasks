import { describe, expect, it } from '@ohos/hypium';
import {
  explicitShareError,
  explicitShareFromParameters,
  isHttpUrl,
  isShareAction,
  normalizeSharedText,
  SHARE_ACTION_SEND,
  SHARE_ERROR_PARAMETER,
  SHARE_NOTE_PARAMETER,
  SHARE_TITLE_PARAMETER,
  SHARE_TITLE_LIMIT
} from '../main/ets/data/ShareLaunchLogic';

export default function shareLaunchLogicTest() {
  describe('ShareLaunchLogic', () => {
    it('normalizesPlainTextAndKeepsFullLongContent', 0, () => {
      const raw = `  ${'分享文字'.repeat(100)}  `;
      const parsed = normalizeSharedText(raw);
      expect(parsed.title.length <= SHARE_TITLE_LIMIT).assertTrue();
      expect(parsed.truncated).assertTrue();
      expect(parsed.note).assertEqual(raw.trim());
      expect(parsed.fullLength).assertEqual(raw.trim().length);
    });

    it('preservesLongUrlsInEditableDescription', 0, () => {
      const url = `https://example.com/archive?q=${'a'.repeat(360)}`;
      const parsed = normalizeSharedText(url);
      expect(parsed.isUrl).assertTrue();
      expect(parsed.title.length).assertEqual(SHARE_TITLE_LIMIT);
      expect(parsed.note).assertEqual(url);
      expect(parsed.note.indexOf('https://example.com/archive?q=')).assertEqual(0);
    });

    it('keepsShortUrlsCompleteInTitle', 0, () => {
      const url = 'https://example.com/tasks/42';
      const parsed = normalizeSharedText(url);
      expect(parsed.title).assertEqual(url);
      expect(parsed.note).assertEqual('');
      expect(parsed.truncated).assertFalse();
    });

    it('handlesEmptyTextAndActions', 0, () => {
      const parsed = normalizeSharedText('   \n  ');
      expect(parsed.title).assertEqual('');
      expect(parsed.fullLength).assertEqual(0);
      expect(isShareAction(SHARE_ACTION_SEND)).assertTrue();
      expect(isShareAction('action.system.home')).assertFalse();
      expect(isHttpUrl('https://example.com/a')).assertTrue();
      expect(isHttpUrl('说明 https://example.com/a')).assertFalse();
    });

    it('doesNotSplitSurrogatePairsWhenTruncating', 0, () => {
      const raw = `${'a'.repeat(299)}😀尾`;
      const parsed = normalizeSharedText(raw);
      expect(parsed.title.length).assertEqual(299);
      expect(parsed.title.charCodeAt(298)).assertEqual(97);
      expect(parsed.note).assertEqual(raw);
    });

    it('readsExplicitExtensionLaunchParameters', 0, () => {
      const parameters: Record<string, Object> = {};
      parameters[SHARE_TITLE_PARAMETER] = '来自系统分享';
      parameters[SHARE_NOTE_PARAMETER] = '完整合成原文';
      const shared = explicitShareFromParameters(parameters);
      expect(shared !== undefined).assertTrue();
      expect(shared?.title).assertEqual('来自系统分享');
      expect(shared?.note).assertEqual('完整合成原文');
      expect(explicitShareError(parameters)).assertEqual('');
      parameters[SHARE_ERROR_PARAMETER] = '无法读取分享文本';
      expect(explicitShareError(parameters)).assertEqual('无法读取分享文本');
    });
  });
}

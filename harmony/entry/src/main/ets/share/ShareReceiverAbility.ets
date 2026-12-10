// ShareExtensionAbility for text/link shares. It extracts a title from the
// shared record (or fallback URI), launches EntryAbility with qh_share_*
// parameters and terminates itself. It never writes tasks: the main ability
// resolves the active workspace and fills the quick-add draft.
// Android counterpart: the ACTION_SEND handling in MainActivity.
import {
  ShareExtensionAbility,
  UIExtensionContentSession,
  Want
} from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import {
  normalizeSharedText,
  SHARE_ERROR_PARAMETER,
  SHARE_NOTE_PARAMETER,
  SHARE_TITLE_PARAMETER
} from '../data/ShareLaunchLogic';

const DOMAIN: number = 0x0000;
const TAG: string = 'QinghuiShareExtension';
const BUNDLE_NAME: string = 'com.qinghui.tasks';
const MODULE_NAME: string = 'entry';
const ABILITY_NAME: string = 'EntryAbility';
const UTD_HYPERLINK: string = 'general.hyperlink';

function recordContent(records: systemShare.SharedRecord[]): string {
  // Prefer the explicit hyperlink record so a shared link keeps its URL instead
  // of a provider preview title; otherwise take the first non-empty text.
  for (let index = 0; index < records.length; index += 1) {
    const record = records[index];
    if (record.utd === UTD_HYPERLINK &&
      typeof record.content === 'string' &&
      record.content.trim().length > 0) {
      return record.content;
    }
  }
  for (let index = 0; index < records.length; index += 1) {
    const content = records[index].content;
    if (typeof content === 'string' && content.trim().length > 0) {
      return content;
    }
  }
  return '';
}

export default class ShareReceiverAbility extends ShareExtensionAbility {
  onSessionCreate(want: Want, session: UIExtensionContentSession): void {
    // Reading shared data can fail on provider issues; retry with want.uri and
    // then launch with an error so the user still reaches quick add instead of
    // being stranded in the share sheet.
    systemShare.getSharedData(want).then((data: systemShare.SharedData) => {
      const records = data.getRecords();
      const raw = recordContent(records).length > 0
        ? recordContent(records)
        : (want.uri !== undefined ? want.uri : '');
      const parsed = normalizeSharedText(raw);
      if (parsed.title.length === 0) {
        this.launchMain(session, '', '', '分享内容为空，未能打开快速录入。');
        return;
      }
      this.launchMain(session, parsed.title, parsed.note, '');
    }).catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'Share content parsing failed: %{public}s', error.message);
      const fallback = want.uri !== undefined ? normalizeSharedText(want.uri) : undefined;
      if (fallback !== undefined && fallback.title.length > 0) {
        this.launchMain(session, fallback.title, fallback.note, '');
      } else {
        this.launchMain(session, '', '', '无法读取分享文本，已保留主页操作。');
      }
    });
  }

  private launchMain(
    session: UIExtensionContentSession,
    title: string,
    note: string,
    error: string
  ): void {
    // Only qh_share_* keys are forwarded. The launched ability must not trust
    // task or account identifiers from a share payload; workspace isolation is
    // resolved after launch from the signed-in session.
    const parameters: Record<string, Object> = {};
    if (title.length > 0) {
      parameters[SHARE_TITLE_PARAMETER] = title;
      parameters[SHARE_NOTE_PARAMETER] = note;
    }
    if (error.length > 0) {
      parameters[SHARE_ERROR_PARAMETER] = error;
    }
    const launchWant: Want = {
      bundleName: BUNDLE_NAME,
      moduleName: MODULE_NAME,
      abilityName: ABILITY_NAME,
      parameters: parameters
    };
    this.context.startAbility(launchWant).then(() => {
      session.terminateSelf().catch(() => {
      });
    }).catch((startError: Error) => {
      hilog.error(
        DOMAIN,
        TAG,
        'Failed to launch main entry: %{public}s',
        startError.message
      );
      session.terminateSelf().catch(() => {
      });
    });
  }
}

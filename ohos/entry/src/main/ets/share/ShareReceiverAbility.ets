import {
  ShareExtensionAbility,
  UIExtensionContentSession,
  Want
} from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'QinghuiShareExtension';
const BUNDLE_NAME: string = 'com.qinghui.qinghui_tasks';
const MODULE_NAME: string = 'entry';
const ABILITY_NAME: string = 'EntryAbility';
const UTD_HYPERLINK: string = 'general.hyperlink';
const MAX_SHARED_TEXT: number = 4000;

function normalizeSharedText(raw: string): string {
  const value = raw.trim();
  if (value.length <= MAX_SHARED_TEXT) return value;
  let end = MAX_SHARED_TEXT;
  const last = value.charCodeAt(end - 1);
  if (last >= 0xD800 && last <= 0xDBFF) end -= 1;
  return value.substring(0, end);
}

function sharedRecordText(records: systemShare.SharedRecord[]): string {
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
    systemShare.getSharedData(want).then((data: systemShare.SharedData) => {
      const raw = sharedRecordText(data.getRecords());
      const fallback = typeof want.uri === 'string' ? want.uri : '';
      const text = normalizeSharedText(raw.length > 0 ? raw : fallback);
      this.launchMain(session, text);
    }).catch((error: Error) => {
      hilog.warn(
        DOMAIN,
        TAG,
        'Share content parsing failed: %{public}s',
        error.message
      );
      const fallback = typeof want.uri === 'string' ? normalizeSharedText(want.uri) : '';
      this.launchMain(session, fallback);
    });
  }

  private launchMain(session: UIExtensionContentSession, text: string): void {
    const parameters: Record<string, Object> = {
      'qh_form_action': 'quick_add',
      'qh_form_source': 'share'
    };
    if (text.length > 0) {
      parameters['qh_launch_text'] = text;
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
    }).catch((error: Error) => {
      hilog.error(
        DOMAIN,
        TAG,
        'Failed to launch main entry: %{public}s',
        error.message
      );
      session.terminateSelf().catch(() => {
      });
    });
  }
}

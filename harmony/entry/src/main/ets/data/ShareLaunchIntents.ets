import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import {
  explicitShareError,
  explicitShareFromParameters,
  isShareAction,
  normalizeSharedText,
  SharedLaunchContent
} from './ShareLaunchLogic';
import { publishShareLaunch } from './TaskChangeBus';

const DOMAIN: number = 0x0000;
const TAG: string = 'QinghuiShare';

export class ShareLaunchIntents {
  private static pending: SharedLaunchContent[] = [];
  private static errors: string[] = [];

  static capture(want: Want): void {
    if (!isShareAction(want.action)) {
      return;
    }
    systemShare.getSharedData(want).then((data: systemShare.SharedData) => {
      const records = data.getRecords();
      let raw = '';
      for (let index = 0; index < records.length; index += 1) {
        const content = records[index].content;
        if (typeof content === 'string' && content.trim().length > 0) {
          raw = content;
          break;
        }
      }
      const parsed = normalizeSharedText(raw);
      if (parsed.title.length === 0) {
        ShareLaunchIntents.errors.push('分享内容为空，未能打开快速录入。');
      } else {
        ShareLaunchIntents.pending.push(parsed);
      }
      publishShareLaunch();
    }).catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'Share content parsing failed: %{public}s', error.message);
      ShareLaunchIntents.errors.push('无法读取分享文本，已保留主页操作。');
      publishShareLaunch();
    });
  }

  static captureExplicit(want: Want): void {
    const error = explicitShareError(want.parameters);
    if (error.length > 0) {
      ShareLaunchIntents.errors.push(error);
      publishShareLaunch();
      return;
    }
    const shared = explicitShareFromParameters(want.parameters);
    if (shared !== undefined) {
      ShareLaunchIntents.pending.push(shared);
      publishShareLaunch();
    }
  }

  static hasPending(): boolean {
    return ShareLaunchIntents.pending.length > 0 || ShareLaunchIntents.errors.length > 0;
  }

  static takeNextError(): string {
    return ShareLaunchIntents.errors.length > 0
      ? ShareLaunchIntents.errors.shift() as string
      : '';
  }

  static takeNext(): SharedLaunchContent | undefined {
    return ShareLaunchIntents.pending.length > 0
      ? ShareLaunchIntents.pending.shift()
      : undefined;
  }
}

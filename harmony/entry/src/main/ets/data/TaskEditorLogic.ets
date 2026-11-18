import { isValidIsoDate } from './RepeatProjection';

export function buildEditorSignature(values: string[]): string {
  return values.join('\u0001');
}

export function editorDateLabel(isoDate: string, today: string): string {
  if (isoDate.length === 0) {
    return '设日期';
  }
  if (!isValidIsoDate(isoDate)) {
    return isoDate;
  }
  const parts = isoDate.split('-');
  const date = new Date(Date.UTC(
    Number(parts[0]),
    Number(parts[1]) - 1,
    Number(parts[2])
  ));
  const weekdays = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
  return `${Number(parts[1])}月${Number(parts[2])}日 ${weekdays[date.getUTCDay()]}`;
}

export function normalizeIdList(ids: string[]): string[] {
  const result: string[] = [];
  ids.forEach((id: string) => {
    if (id.length > 0 && result.indexOf(id) < 0) {
      result.push(id);
    }
  });
  return result;
}

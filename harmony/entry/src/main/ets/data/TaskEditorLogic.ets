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
  if (isoDate === today) {
    return '今天';
  }
  const parts = isoDate.split('-');
  return `${Number(parts[1])}月${Number(parts[2])}日`;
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

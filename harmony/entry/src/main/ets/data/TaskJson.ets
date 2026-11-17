let checklistSequence: number = 0;

interface ReminderValue {
  time?: string;
}

class ChecklistValue {
  id?: string;
  title?: string;
  completed?: boolean;
}

class ChecklistEncoded {
  id: string;
  title: string;
  completed: boolean;

  constructor(id: string, title: string, completed: boolean) {
    this.id = id;
    this.title = title;
    this.completed = completed;
  }
}

export class ChecklistItem {
  id: string;
  title: string;
  completed: boolean;

  constructor(id: string, title: string, completed: boolean = false) {
    this.id = id;
    this.title = title;
    this.completed = completed;
  }
}

export function newChecklistId(): string {
  checklistSequence += 1;
  return `check-${Date.now()}-${checklistSequence}`;
}

export function decodeChecklistItems(raw: string): ChecklistItem[] {
  if (raw.trim().length === 0) {
    return [];
  }
  try {
    const decoded = JSON.parse(raw) as ChecklistValue[];
    if (!Array.isArray(decoded)) {
      return [];
    }
    return decoded.map((item: ChecklistValue, index: number): ChecklistItem =>
      new ChecklistItem(
        typeof item.id === 'string' && item.id.length > 0 ? item.id : `check-${index}`,
        typeof item.title === 'string' ? item.title : '',
        item.completed === true
      ));
  } catch (error) {
    return [];
  }
}

export function encodeChecklistItems(items: ChecklistItem[]): string {
  if (items.length === 0) {
    return '';
  }
  return JSON.stringify(items
    .filter((item: ChecklistItem) => item.title.trim().length > 0)
    .map((item: ChecklistItem) => new ChecklistEncoded(
      item.id,
      item.title.trim(),
      item.completed
    )));
}

export function decodeReminderTimes(raw: string): string[] {
  if (raw.trim().length === 0) {
    return [];
  }
  try {
    const decoded = JSON.parse(raw) as Object[];
    if (!Array.isArray(decoded)) {
      return [];
    }
    const result: string[] = [];
    decoded.forEach((item: Object) => {
      if (typeof item === 'string') {
        const value = item as string;
        if (/^\d{2}:\d{2}$/.test(value) && result.indexOf(value) < 0) {
          result.push(value);
        }
      } else if (item !== null) {
        const value = item as ReminderValue;
        if (typeof value.time === 'string' &&
          /^\d{2}:\d{2}$/.test(value.time) &&
          result.indexOf(value.time) < 0) {
          result.push(value.time);
        }
      }
    });
    return result;
  } catch (error) {
    return [];
  }
}

export function encodeReminderTimes(times: string[]): string {
  return times.length === 0 ? '' : JSON.stringify(times);
}

export function withReminderTime(raw: string, time: string): string {
  const times = decodeReminderTimes(raw);
  if (times.indexOf(time) < 0) {
    times.push(time);
  }
  times.sort((left: string, right: string): number => left.localeCompare(right));
  return encodeReminderTimes(times);
}

export function withoutReminderTime(raw: string, time: string): string {
  return encodeReminderTimes(
    decodeReminderTimes(raw).filter((item: string) => item !== time)
  );
}

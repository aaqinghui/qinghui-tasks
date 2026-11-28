export class TaskFormAppearance {
  surface: string = '';
  ink: string = '';
  muted: string = '';
  mutedStrong: string = '';
  line: string = '';
  action: string = '';
  actionSoft: string = '';
  danger: string = '';
  radius: number = 16;
  gap: number = 10;
  rowRadius: number = 8;
  actionRadius: number = 12;
  quickFirst: boolean = false;
  dividers: boolean = false;
}

export function decodeTaskFormAppearance(raw: string): TaskFormAppearance {
  if (raw.length > 0) {
    try {
      const appearance = JSON.parse(raw) as TaskFormAppearance;
      if (appearance.surface.length > 0 && appearance.gap >= 6 && appearance.gap <= 14) {
        return appearance;
      }
    } catch (error) {
      // An older or empty binding uses the Form Kit light/dark resources.
    }
  }
  return new TaskFormAppearance();
}

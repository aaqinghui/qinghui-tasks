// Serialized appearance payload for Form Kit cards. The card process can
// outlive the publisher, so fields are strings with empty meaning "use the Form
// Kit resource fallback"; decode rejects malformed payloads as a whole.
export class TaskFormAppearance {
  surface: string = '';
  ink: string = '';
  muted: string = '';
  mutedStrong: string = '';
  line: string = '';
  action: string = '';
  onAction: string = '';
  actionSoft: string = '';
  event: string = '';
  danger: string = '';
  radius: number = 16;
  gap: number = 10;
  rowRadius: number = 8;
  actionRadius: number = 12;
  eventRadius: number = 2;
}

export function decodeTaskFormAppearance(raw: string): TaskFormAppearance {
  // Binding data may come from an older publisher after an upgrade. Accept only
  // a payload with the minimum renderable fields and fill fields added later.
  if (raw.length > 0) {
    try {
      const appearance = JSON.parse(raw) as TaskFormAppearance;
      if (appearance.surface.length > 0 && appearance.gap >= 6 && appearance.gap <= 14) {
        if (typeof appearance.onAction !== 'string') {
          appearance.onAction = '#FFFFFF';
        }
        if (typeof appearance.event !== 'string' || appearance.event.length === 0) {
          appearance.event = '#CEE3FF';
        }
        if (typeof appearance.eventRadius !== 'number') {
          appearance.eventRadius = 2;
        }
        return appearance;
      }
    } catch (error) {
      // An older or empty binding uses the Form Kit light/dark resources.
    }
  }
  return new TaskFormAppearance();
}

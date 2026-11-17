export type ExternalCalendarChangeListener = () => void;

let listeners: ExternalCalendarChangeListener[] = [];

export function publishExternalCalendarChanged(): void {
  const current = listeners.slice();
  current.forEach((listener: ExternalCalendarChangeListener) => listener());
}

export function subscribeExternalCalendarChanged(
  listener: ExternalCalendarChangeListener
): void {
  if (listeners.indexOf(listener) < 0) {
    listeners.push(listener);
  }
}

export function unsubscribeExternalCalendarChanged(
  listener: ExternalCalendarChangeListener
): void {
  listeners = listeners.filter((item: ExternalCalendarChangeListener) => item !== listener);
}

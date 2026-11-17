export function legacyQhGlyphName(kind: string): string {
  if (kind === 'plus') {
    return 'add';
  }
  if (kind === 'task') {
    return 'list';
  }
  if (kind === 'more') {
    return 'more_vertical';
  }
  if (kind === 'back' || kind === 'left') {
    return 'arrow_back';
  }
  if (kind === 'right' || kind === 'chevron') {
    return 'chevron_right';
  }
  return kind;
}

import { KeyCode } from '@kit.InputKit';

export type DocumentBoundary = 'start' | 'end';

export interface DocumentSelection {
  anchor: number;
  start: number;
  end: number;
}

export function documentSelectionKey(event: KeyEvent): DocumentBoundary | undefined {
  if (event.type !== KeyType.Down) { return undefined; }
  const keypad = event.isNumLockOn === false;
  const home = event.keyCode === KeyCode.KEYCODE_MOVE_HOME || keypad && event.keyCode === KeyCode.KEYCODE_NUMPAD_7;
  const end = event.keyCode === KeyCode.KEYCODE_MOVE_END || keypad && event.keyCode === KeyCode.KEYCODE_NUMPAD_1;
  if ((!home && !end) || !event.getModifierKeyState?.(['Ctrl']) || !event.getModifierKeyState?.(['Shift']) ||
    event.getModifierKeyState?.(['Alt']) || event.metaKey) { return undefined; }
  return home ? 'start' : 'end';
}

export function selectionToDocumentBoundary(boundary: DocumentBoundary, length: number, caret: number,
  first: number, last: number, previous?: DocumentSelection): DocumentSelection | undefined {
  if (first === -1 && last === -1) { first = caret; last = caret; }
  const start = Math.min(first, last);
  const end = Math.max(first, last);
  if (!Number.isInteger(start) || !Number.isInteger(end) || start < 0 || end > length ||
    !Number.isInteger(caret) || caret < start || caret > end) { return undefined; }
  // ArkUI's public setter accepts an ordered range, even for a backwards
  // selection. Keep the anchor while that range is still the native selection.
  let anchor: number;
  if (previous && previous.start === start && previous.end === end) { anchor = previous.anchor; }
  else if (caret === start) { anchor = end; }
  else if (caret === end) { anchor = start; }
  else { return undefined; }
  const extent = boundary === 'start' ? 0 : length;
  return { anchor, start: Math.min(anchor, extent), end: Math.max(anchor, extent) };
}

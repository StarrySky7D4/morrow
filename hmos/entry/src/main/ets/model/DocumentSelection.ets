import { KeyCode } from '@kit.InputKit';
import native from 'libmorrow.so';

export type DocumentBoundary = 'start' | 'end';
export type RestoreDocumentSelection = (text: string, anchor: number, extent: number) => void;

export interface DocumentSelection {
  anchor: number;
  start: number;
  end: number;
}

const selectionNavigationKeys: KeyCode[] = [
  KeyCode.KEYCODE_DPAD_LEFT, KeyCode.KEYCODE_DPAD_RIGHT, KeyCode.KEYCODE_DPAD_UP, KeyCode.KEYCODE_DPAD_DOWN,
  KeyCode.KEYCODE_MOVE_HOME, KeyCode.KEYCODE_MOVE_END
];
const keypadSelectionNavigationKeys: KeyCode[] = [
  KeyCode.KEYCODE_NUMPAD_1, KeyCode.KEYCODE_NUMPAD_2, KeyCode.KEYCODE_NUMPAD_4,
  KeyCode.KEYCODE_NUMPAD_6, KeyCode.KEYCODE_NUMPAD_7, KeyCode.KEYCODE_NUMPAD_8
];

export function isSelectionNavigationKey(event: KeyEvent): boolean {
  return event.type === KeyType.Down && !!event.getModifierKeyState?.(['Shift']) &&
    !event.getModifierKeyState?.(['Alt']) && !event.metaKey &&
    (selectionNavigationKeys.includes(event.keyCode) ||
      event.isNumLockOn === false && keypadSelectionNavigationKeys.includes(event.keyCode));
}

export function selectionAtExtent(anchor: number, extent: number): DocumentSelection {
  return { anchor, start: Math.min(anchor, extent), end: Math.max(anchor, extent) };
}

export function selectionExtent(selection: DocumentSelection): number {
  return selection.anchor === selection.start ? selection.end : selection.start;
}

export function validSelectionOffset(text: string, offset: number): boolean {
  if (!Number.isInteger(offset) || offset < 0 || offset > text.length) { return false; }
  if (offset === 0 || offset === text.length) { return true; }
  const before = text.charCodeAt(offset - 1), after = text.charCodeAt(offset);
  return before < 0xD800 || before > 0xDBFF || after < 0xDC00 || after > 0xDFFF;
}

export function matchesDocumentSelection(selection: DocumentSelection, caret: number, start: number, end: number): boolean {
  if (start === -1 && end === -1) { start = caret; end = caret; }
  return selection.start === start && selection.end === end;
}

export function backwardSelectionNeedsCaret(selection: DocumentSelection, caret: number): boolean {
  return selection.start < selection.end && selection.anchor === selection.end && caret === selection.end;
}

export function horizontalSelectionExtent(event: KeyEvent, text: string, selection: DocumentSelection): number {
  const keypad = event.isNumLockOn === false;
  const left = event.keyCode === KeyCode.KEYCODE_DPAD_LEFT || keypad && event.keyCode === KeyCode.KEYCODE_NUMPAD_4;
  const right = event.keyCode === KeyCode.KEYCODE_DPAD_RIGHT || keypad && event.keyCode === KeyCode.KEYCODE_NUMPAD_6;
  if (!left && !right) { return -1; }
  return native.editorSelectionBoundary(text, selectionExtent(selection), right, !!event.getModifierKeyState?.(['Ctrl']));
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
  return selectionAtExtent(anchor, boundary === 'start' ? 0 : length);
}

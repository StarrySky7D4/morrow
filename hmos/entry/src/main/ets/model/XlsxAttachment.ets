import native from 'libmorrow.so';
import { fileIo as fs } from '@kit.CoreFileKit';
import { ATTACHMENT_EXPORT_LIMIT, VerifiedPreview } from './AttachmentFiles';

export interface XlsxPosition { row: number; column: number; }
export interface XlsxCell extends XlsxPosition {
  rows: number; columns: number; source_row: number; source_column: number;
  value: string | null; formula: string | null;
}
export interface XlsxSheetView extends XlsxPosition {
  sheets: string[]; sheet: number; rows: number; columns: number;
  last_row: number; last_column: number; cells: XlsxCell[];
}
interface XlsxReply { ok: boolean; view?: XlsxSheetView; }

const maxRows: number = 1048576;
const maxColumns: number = 16384;
export const xlsxPageRows: number = 24;
export const xlsxPageColumns: number = 6;
const replyLimit: number = 25 * 1024 * 1024;

function integerIn(value: number, min: number, max: number): boolean {
  return Number.isSafeInteger(value) && value >= min && value <= max;
}

export function xlsxColumn(column: number): string {
  let label = '';
  for (let rest = column; rest > 0; rest = Math.floor((rest - 1) / 26)) {
    label = String.fromCharCode(65 + (rest - 1) % 26) + label;
  }
  return label;
}

export function xlsxAddress(row: number, column: number): string { return xlsxColumn(column) + row.toString(); }

export function xlsxPosition(input: string): XlsxPosition | undefined {
  const address = /^\$?([a-z]{1,3})\$?([1-9]\d{0,6})$/i.exec(input.trim());
  if (!address) { return undefined; }
  const row = Number(address[2]);
  const label = address[1].toUpperCase();
  let column = 0;
  for (let index = 0; index < label.length; index++) { column = column * 26 + label.charCodeAt(index) - 64; }
  return row <= maxRows && column <= maxColumns ? { row, column } : undefined;
}

function validView(view: XlsxSheetView, sheet: number | null, row: number, column: number): boolean {
  if (!Array.isArray(view.sheets) || !view.sheets.length || view.sheets.length > 4096 ||
    view.sheets.some((name: string): boolean => typeof name !== 'string' || !name || name.length > 1024) ||
    !integerIn(view.sheet, 0, view.sheets.length - 1) || (sheet !== null && sheet !== view.sheet) ||
    view.row !== row || view.column !== column || !integerIn(view.last_row, row, maxRows) ||
    !integerIn(view.last_column, column, maxColumns) ||
    view.rows !== Math.min(xlsxPageRows, view.last_row - row + 1) ||
    view.columns !== Math.min(xlsxPageColumns, view.last_column - column + 1) ||
    !Array.isArray(view.cells) || view.cells.length > view.rows * view.columns) {
    return false;
  }
  const occupied: boolean[] = new Array<boolean>(view.rows * view.columns).fill(false);
  for (const cell of view.cells) {
    if (!cell || !integerIn(cell.row, row, row + view.rows - 1) ||
      !integerIn(cell.column, column, column + view.columns - 1) ||
      !integerIn(cell.rows, 1, view.rows - (cell.row - row)) ||
      !integerIn(cell.columns, 1, view.columns - (cell.column - column)) ||
      !integerIn(cell.source_row, 1, cell.row) || !integerIn(cell.source_column, 1, cell.column) ||
      (cell.source_row < cell.row && cell.row !== row) || (cell.source_column < cell.column && cell.column !== column) ||
      (cell.value !== null && typeof cell.value !== 'string') || (cell.formula !== null && typeof cell.formula !== 'string')) {
      return false;
    }
    for (let y = cell.row; y < cell.row + cell.rows; y++) {
      for (let x = cell.column; x < cell.column + cell.columns; x++) {
        const index = (y - row) * view.columns + (x - column);
        if (occupied[index]) { return false; }
        occupied[index] = true;
      }
    }
  }
  return occupied.every((slot: boolean): boolean => slot);
}

export async function readAttachmentXlsx(preview: VerifiedPreview, sheet: number | null, row: number,
  column: number): Promise<XlsxSheetView> {
  const length = Number(preview.byte_length);
  if (preview.purpose !== 'dialog' || !preview.name.toLowerCase().endsWith('.xlsx') ||
    !integerIn(length, 1, ATTACHMENT_EXPORT_LIMIT) || !/^[0-9a-f]{64}$/.test(preview.sha256) ||
    (sheet !== null && !integerIn(sheet, 0, 4095)) || !integerIn(row, 1, maxRows) || !integerIn(column, 1, maxColumns)) {
    throw new Error('XlsxAttachmentUnreadable');
  }
  const file = await fs.open(preview.path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
  try {
    const wire = await native.attachmentXlsx(JSON.stringify({ byte_length: length, sha256: preview.sha256, sheet, row, column }), file.fd);
    if (wire.length > replyLimit) { throw new Error('XlsxAttachmentUnreadable'); }
    const reply = JSON.parse(wire) as XlsxReply;
    const view = reply?.view;
    if (reply?.ok !== true || !view || !validView(view, sheet, row, column)) {
      throw new Error('XlsxAttachmentUnreadable');
    }
    return view;
  } finally { await fs.close(file); }
}

export function xlsxRangeText(view: XlsxSheetView): string {
  const rows: string[][] = [];
  for (let row = 0; row < view.rows; row++) {
    rows.push(new Array<string>(view.columns).fill(''));
  }
  for (const cell of view.cells) {
    const value = cell.value ?? '';
    rows[cell.row - view.row][cell.column - view.column] = /["\t\r\n]/.test(value) ? '"' + value.replace(/"/g, '""') + '"' : value;
  }
  return rows.map((row: string[]): string => row.join('\t')).join('\n');
}

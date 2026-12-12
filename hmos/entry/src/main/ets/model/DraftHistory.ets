import { DraftRecord, validGeneration } from './EditorDraft';

export interface DraftHistoryProof {
  card_id: string;
  draft_id: string;
  generation: string;
  request_sha256: string;
  archive_operation: string;
}
export interface DraftHistoryRow extends DraftHistoryProof {
  title: string;
  preview: string;
  windows_history?: boolean;
}
export interface DraftHistoryPage {
  rows: DraftHistoryRow[];
  next_cursor: string;
  daily_count: number;
  archived_count: number;
}
export interface DraftHistoryReply {
  page: DraftHistoryPage | null;
  archive_operation: string;
  blocked: boolean;
}
export interface DraftArchiveAttempt {
  library: string;
  row: DraftHistoryRow;
  operation: string;
}
export class DraftHistoryRequest {
  cursor: string = '';
  proof?: DraftHistoryProof;
  operation: string = '';
}
export class DraftHistoryCommand {
  action: string = '';
  draft_history: DraftHistoryRequest = new DraftHistoryRequest();
}
export function copyHistoryProof(row: DraftHistoryProof): DraftHistoryProof {
  return { card_id: row.card_id, draft_id: row.draft_id, generation: row.generation,
    request_sha256: row.request_sha256, archive_operation: row.archive_operation };
}
export function validDraftHistoryPage(page: DraftHistoryPage): boolean {
  return Array.isArray(page?.rows) && page.rows.length <= 16 && typeof page.next_cursor === 'string' &&
    (page.next_cursor === '' || /^morrow-host-editor-draft-[0-9a-f]{64}$/.test(page.next_cursor) && page.rows.length === 16) &&
    Number.isSafeInteger(page.daily_count) && page.daily_count >= 0 && page.daily_count <= 256 &&
    Number.isSafeInteger(page.archived_count) && page.archived_count >= 0 && page.archived_count <= 4096 &&
    page.rows.every((row: DraftHistoryRow): boolean => !!row && typeof row.card_id === 'string' && row.card_id.length > 0 &&
      typeof row.draft_id === 'string' && row.draft_id.length > 0 && validGeneration(row.generation) &&
      row.generation !== '0' && (row.windows_history === undefined || typeof row.windows_history === 'boolean') &&
      (row.generation === '1') === (row.windows_history === true) && /^[0-9a-f]{64}$/.test(row.request_sha256) &&
      typeof row.archive_operation === 'string' && typeof row.title === 'string' && typeof row.preview === 'string');
}
export function sameRetirement(a: DraftHistoryProof, b: DraftHistoryProof): boolean {
  return a.card_id === b.card_id && a.draft_id === b.draft_id && a.generation === b.generation &&
    a.request_sha256 === b.request_sha256;
}
export function sameDraftHistoryProof(a: DraftHistoryProof, b: DraftHistoryProof): boolean {
  return sameRetirement(a, b) && a.archive_operation === b.archive_operation;
}
export function historyWithArchive(row: DraftHistoryRow, operation: string): DraftHistoryRow {
  return { card_id: row.card_id, draft_id: row.draft_id, generation: row.generation, request_sha256: row.request_sha256,
    title: row.title, preview: row.preview, windows_history: row.windows_history, archive_operation: operation };
}
export function matchesRetiredDraft(proof: DraftHistoryProof, record: DraftRecord): boolean {
  return !!record?.scope && record.scope.card_id === proof.card_id && record.scope.draft_id === proof.draft_id &&
    record.active === false && record.current_active === false && record.repeated === false &&
    record.generation === proof.generation && record.current_generation === proof.generation &&
    (proof.generation === '1') === !!record.windows_history &&
    record.request_sha256 === proof.request_sha256;
}

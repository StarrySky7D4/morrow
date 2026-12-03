import { Values, validateValues } from './EditorDraft';
import { EditorIntentProof, copyEditorIntentProof, sameEditorIntentProof, validateEditorIntentProof } from './EditorBusinessSession';

export type HandoffStatus = 'pending' | 'child_committed' | 'parent_retired' | 'closed' | 'cancelled' | 'conflict';
export type HandoffStep = 'complete' | 'retire' | 'close' | 'cancel';

export interface HandoffRow {
  proof: EditorIntentProof;
  card_id: string;
  title: string;
  status: HandoffStatus;
}

export interface HandoffPage {
  rows: HandoffRow[];
  next_after: string;
}

export interface HandoffDetail {
  row: HandoffRow;
  observed: string;
  parent_draft_id: string;
  child_draft_id: string;
  child_active: boolean;
  can_cancel: boolean;
  values: Values;
  asset_names: string[];
}

export interface HandoffReply {
  page: HandoffPage | null;
  detail: HandoffDetail | null;
}

class HandoffRequest {
  step: string = 'list';
  after: string = '';
  proof?: EditorIntentProof;
  observed: string = '';
}

export class HandoffRecoveryCommand {
  action: string = 'draft_handoff_recovery';
  handoff_recovery: HandoffRequest = new HandoffRequest();
  constructor(step: string, after: string = '', proof?: EditorIntentProof, observed: string = '') {
    this.handoff_recovery.step = step;
    this.handoff_recovery.after = after;
    if (proof) { this.handoff_recovery.proof = copyEditorIntentProof(proof); }
    this.handoff_recovery.observed = observed;
  }
}

const STATUSES: HandoffStatus[] = ['pending', 'child_committed', 'parent_retired', 'closed', 'cancelled', 'conflict'];

export function handoffStatusLabel(status: HandoffStatus): string {
  switch (status) {
    case 'pending': return '后继草稿尚未建立';
    case 'child_committed': return '后继草稿已保存，原草稿尚未停用';
    case 'parent_retired': return '原草稿已停用';
    case 'closed': return '交接已完成';
    case 'cancelled': return '交接已取消';
    case 'conflict': return '当前状态已变化，需要核对';
  }
}

export function handoffActionLabel(step: HandoffStep): string {
  switch (step) {
    case 'complete': return '建立后继草稿';
    case 'retire': return '停用原草稿';
    case 'close': return '完成交接';
    case 'cancel': return '取消交接';
  }
}

export function handoffActionPrompt(step: HandoffStep): string {
  switch (step) {
    case 'complete': return '使用已保存的交接记录建立后继草稿，正式卡片保持原状。';
    case 'retire': return '后继草稿已经保存。将原草稿标记为停用，原文仍可在草稿历史查看。';
    case 'close': return '确认结束这次交接并保留历史记录。';
    case 'cancel': return '取消这次尚未建立后继草稿的交接。原草稿及已保存的交接内容仍可查看。';
  }
}

export function handoffResult(step: HandoffStep): HandoffStatus {
  switch (step) {
    case 'complete': return 'child_committed';
    case 'retire': return 'parent_retired';
    case 'close': return 'closed';
    case 'cancel': return 'cancelled';
  }
}

export class HandoffOperationRejected extends Error {}

export function handoffSteps(detail: HandoffDetail): HandoffStep[] {
  switch (detail.row.status) {
    case 'pending': return detail.can_cancel ? ['complete', 'cancel'] : ['complete'];
    case 'child_committed': return ['retire'];
    case 'parent_retired': return ['close'];
    case 'conflict': return detail.can_cancel ? ['cancel'] : [];
    default: return [];
  }
}

function identity(value: string): boolean {
  return typeof value === 'string' && value.length > 0 && value.length <= 256 && !/[\u0000-\u001f\u007f-\u009f/\\:]/.test(value);
}

function validateRow(row: HandoffRow): void {
  if (!row || !identity(row.card_id) || typeof row.title !== 'string' ||
    !STATUSES.includes(row.status)) { throw new Error('Invalid handoff summary'); }
  validateEditorIntentProof(row.proof);
}

export function validateHandoffPage(page: HandoffPage, after: string): void {
  if (!page || !Array.isArray(page.rows) || page.rows.length > 16 || typeof page.next_after !== 'string') {
    throw new Error('Invalid handoff page');
  }
  let previous = after;
  for (const row of page.rows) {
    validateRow(row);
    if (row.proof.intent_id <= previous) { throw new Error('Handoff page order changed'); }
    previous = row.proof.intent_id;
  }
  if (page.next_after && (page.rows.length !== 16 || page.next_after !== previous)) {
    throw new Error('Handoff page cursor changed');
  }
}

export function validateHandoffDetail(detail: HandoffDetail, proof: EditorIntentProof, cardId: string): void {
  validateRow(detail.row);
  if (!sameEditorIntentProof(detail.row.proof, proof) || detail.row.card_id !== cardId ||
    typeof detail.observed !== 'string' || !/^[0-9a-f]{64}$/.test(detail.observed) ||
    !identity(detail.parent_draft_id) || !identity(detail.child_draft_id) || detail.parent_draft_id === detail.child_draft_id ||
    typeof detail.child_active !== 'boolean' || typeof detail.can_cancel !== 'boolean' ||
    detail.can_cancel && !['pending', 'conflict'].includes(detail.row.status) ||
    detail.row.status === 'child_committed' && !detail.child_active ||
    ['pending', 'cancelled'].includes(detail.row.status) && detail.child_active ||
    !Array.isArray(detail.asset_names) || detail.asset_names.length > 20 ||
    detail.asset_names.some((name: string): boolean => typeof name !== 'string')) { throw new Error('Invalid handoff detail'); }
  validateValues(detail.values);
}

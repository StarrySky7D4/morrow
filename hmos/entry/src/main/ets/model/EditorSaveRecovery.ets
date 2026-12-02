import { Values, validGeneration, validateValues } from './EditorDraft';
import { EditorIntentProof, copyEditorIntentProof, sameEditorIntentProof, validateEditorIntentProof } from './EditorBusinessSession';

export type SaveRecoveryStatus = 'pending' | 'committed' | 'conflict' | 'abandoned' | 'confirmed' | 'handoff';
export type SaveRecoveryStep = 'resume' | 'acknowledge' | 'abandon';

export interface SaveRecoveryRow {
  proof: EditorIntentProof;
  card_id: string;
  title: string;
  status: SaveRecoveryStatus;
}

export interface SaveRecoveryPage {
  rows: SaveRecoveryRow[];
  next_after: string;
}

interface CurrentContent {
  title: string;
  description: string;
  revision: string;
  deleted: boolean;
}

export interface SaveRecoveryDetail {
  row: SaveRecoveryRow;
  observed: string;
  can_abandon: boolean;
  newer_draft: boolean;
  source_revision: string;
  committed_revision: string;
  values: Values;
  current: CurrentContent | null;
}

export interface SaveRecoveryReply {
  page: SaveRecoveryPage | null;
  detail: SaveRecoveryDetail | null;
}

class SaveRecoveryRequest {
  step: string = 'list';
  after: string = '';
  proof?: EditorIntentProof;
  observed: string = '';
}

export class SaveRecoveryCommand {
  action: string = 'editor_save_recovery';
  editor_recovery: SaveRecoveryRequest = new SaveRecoveryRequest();

  constructor(step: string, after: string = '', proof?: EditorIntentProof, observed: string = '') {
    this.editor_recovery.step = step;
    this.editor_recovery.after = after;
    if (proof) { this.editor_recovery.proof = copyEditorIntentProof(proof); }
    this.editor_recovery.observed = observed;
  }
}

const STATUSES: SaveRecoveryStatus[] = ['pending', 'committed', 'conflict', 'abandoned', 'confirmed', 'handoff'];

export function saveRecoveryStatusLabel(status: SaveRecoveryStatus): string {
  switch (status) {
    case 'pending': return '原编辑尚未确认';
    case 'committed': return '原编辑已提交';
    case 'conflict': return '当前状态已变化，需要核对';
    case 'abandoned': return '旧编辑已放弃';
    case 'confirmed': return '保存已确认';
    case 'handoff': return '后继草稿已建立';
  }
}

export function saveRecoverySteps(detail: SaveRecoveryDetail): SaveRecoveryStep[] {
  switch (detail.row.status) {
    case 'pending': return detail.can_abandon ? ['resume', 'abandon'] : ['resume'];
    case 'conflict': return detail.can_abandon ? ['abandon'] : [];
    case 'committed': return ['acknowledge'];
    default: return [];
  }
}

export function saveRecoveryActionLabel(step: SaveRecoveryStep, newerDraft: boolean): string {
  switch (step) {
    case 'resume': return '继续原编辑';
    case 'abandon': return '放弃旧编辑';
    case 'acknowledge': return newerDraft ? '保留较新草稿' : '核对并确认';
  }
}

export function saveRecoveryResult(step: SaveRecoveryStep, newerDraft: boolean): SaveRecoveryStatus {
  switch (step) {
    case 'resume': return 'committed';
    case 'abandon': return 'abandoned';
    case 'acknowledge': return newerDraft ? 'handoff' : 'confirmed';
  }
}

function validateRow(row: SaveRecoveryRow): void {
  if (!row || typeof row.card_id !== 'string' || !row.card_id || typeof row.title !== 'string' ||
    !STATUSES.includes(row.status)) { throw new Error('Invalid editor save recovery summary'); }
  validateEditorIntentProof(row.proof);
}

export function validateSaveRecoveryPage(page: SaveRecoveryPage, after: string): void {
  if (!page || !Array.isArray(page.rows) || page.rows.length > 16 || typeof page.next_after !== 'string') {
    throw new Error('Invalid editor save recovery page');
  }
  let previous = after;
  for (const row of page.rows) {
    validateRow(row);
    if (row.proof.intent_id <= previous || !['pending', 'committed', 'conflict'].includes(row.status)) {
      throw new Error('Recovery page order or state changed');
    }
    previous = row.proof.intent_id;
  }
  if (page.next_after && (page.rows.length !== 16 || page.next_after !== previous)) {
    throw new Error('Recovery page cursor changed');
  }
}

export function validateSaveRecoveryDetail(detail: SaveRecoveryDetail, selected: SaveRecoveryRow): void {
  validateRow(detail.row);
  const committed = ['committed', 'confirmed', 'handoff'].includes(detail.row.status);
  if (!sameEditorIntentProof(detail.row.proof, selected.proof) || detail.row.card_id !== selected.card_id ||
    typeof detail.observed !== 'string' || !/^[0-9a-f]{64}$/.test(detail.observed) ||
    !validGeneration(detail.source_revision) ||
    (committed ? !validGeneration(detail.committed_revision) || detail.committed_revision === '0' : detail.committed_revision !== '') ||
    detail.current !== null && (!detail.current || typeof detail.current.title !== 'string' ||
      typeof detail.current.description !== 'string' || typeof detail.current.deleted !== 'boolean' ||
      !validGeneration(detail.current.revision) || detail.current.revision === '0') ||
    typeof detail.can_abandon !== 'boolean' || detail.can_abandon && !['pending', 'conflict'].includes(detail.row.status) ||
    typeof detail.newer_draft !== 'boolean' || detail.newer_draft && detail.row.status !== 'committed') {
    throw new Error('Invalid editor save recovery detail');
  }
  validateValues(detail.values);
}

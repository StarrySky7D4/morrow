import { DraftRecord, DraftSaveFailure, copyRecord, nextGeneration, validateRecord } from './EditorDraft';
import { Command, Reply } from './Workbench';

interface RetirementHistoryRead {
  action: string;
  id: string;
  draft_id: string;
  generation: string;
  draft_operation: string;
}

export class DraftReviewRetirement {
  readonly record: DraftRecord;
  readonly library: string;
  readonly operation: string;
  private readonly retiredGeneration: string;

  constructor(record: DraftRecord, library: string, operation: string) {
    this.record = copyRecord(record);
    this.library = library;
    this.operation = operation;
    this.retiredGeneration = nextGeneration(record.generation);
  }

  matches(library: string, record: DraftRecord): boolean {
    return this.library === library && this.record.scope.card_id === record.scope.card_id &&
      this.record.scope.draft_id === record.scope.draft_id;
  }

  private command(action: string): Command {
    const cmd = new Command(); cmd.action = action;
    cmd.id = this.record.scope.card_id; cmd.draft_id = this.record.scope.draft_id;
    return cmd;
  }

  private verifyRetired(result: Reply, historical: boolean): void {
    const record = result.drafts?.[0];
    if (!result.ok || result.drafts?.length !== 1 || !record || !this.matches(this.library, record) ||
      record.active !== false || record.current_active !== false || record.repeated !== historical ||
      record.generation !== this.retiredGeneration || record.current_generation !== this.retiredGeneration ||
      record.operation_id !== this.record.operation_id || record.request_sha256 !== this.record.request_sha256 ||
      record.fork_retirement || record.business_retirement) {
      throw new Error('Reviewed draft retirement receipt differs');
    }
    validateRecord(record, true);
  }

  async start(send: (wire: string) => Promise<Reply>): Promise<void> {
    const cmd = this.command('draft_discard');
    cmd.generation = this.record.generation; cmd.operation = this.operation;
    const result = await send(JSON.stringify(cmd));
    if (!result.ok || result.effect !== 'committed') {
      throw new DraftSaveFailure(!result.ok && result.effect === 'not_committed', result.error);
    }
    this.verifyRetired(result, false);
  }

  async inspect(send: (wire: string) => Promise<Reply>, canClean: () => boolean): Promise<boolean> {
    const query: RetirementHistoryRead = { action: 'draft_read_history', id: this.record.scope.card_id,
      draft_id: this.record.scope.draft_id, generation: this.retiredGeneration, draft_operation: this.operation };
    const result = await send(JSON.stringify(query));
    if (!result.ok && result.error === 'draft history missing') { return false; }
    this.verifyRetired(result, true);

    const imports = await send(JSON.stringify(this.command('import_list')));
    if (!imports.ok || !Array.isArray(imports.imports)) { throw new Error('Draft import cleanup could not be confirmed'); }
    if (imports.imports.length === 0) { return true; }
    if (!canClean()) { throw new Error('Draft review is no longer current'); }
    // The original inactive journal is proven. Resume only the independent
    // staging cleanup, whose native operations are keyed to the original imports.
    const cleanup = await send(JSON.stringify(this.command('import_reconcile')));
    if (!cleanup.ok || !Array.isArray(cleanup.imports) || cleanup.imports.length !== 0) {
      throw new Error('Draft import cleanup is pending');
    }
    return true;
  }
}

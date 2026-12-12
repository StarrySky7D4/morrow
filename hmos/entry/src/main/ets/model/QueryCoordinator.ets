// Mirrors Flutter QueryCoordinator's selection policy for the development
// adapter. Read requests are serialized and coalesced; issued work is not
// cancelled, and an obsolete reply can never publish into another view.
export class QueryConditions {
  generation: number = 0;
  scope: string = '';
  readOnly: boolean = false;
  section: string = '概览';
  filter: string = '全部';
  text: string = '';
  sort: string = '最近添加';
}
export class QueryState {
  phase: string = 'idle';
  ids: string[] = [];
  refreshing: boolean = false;
  error: string = '';
  terminal: boolean = false;
  capacity: boolean = false;
}
export class QueryFailure extends Error {
  terminal: boolean;
  capacity: boolean;

  constructor(message: string, kind: string) {
    super(message);
    this.terminal = kind === 'terminal' || kind === 'capacity_terminal';
    this.capacity = kind === 'capacity' || kind === 'capacity_terminal';
  }
}
export class QueryCoordinator {
  private conditions: QueryConditions | undefined = undefined;
  private deferred: boolean = false;
  private state: QueryState = new QueryState();
  private serial: number = 0;
  private timer: number = -1;
  private running: boolean = false;
  private due: boolean = false;
  private disposed: boolean = false;
  private operation: string = '';
  // The host owns the results. Store only references for recently confirmed views.
  private completed: Map<string, string> = new Map<string, string>();
  private request: (conditions: QueryConditions, operation: string, admit: () => boolean) => Promise<string[]>;
  private changed: (state: QueryState) => void;
  private newOperation: () => string;
  private debounce: number;
  constructor(request: (conditions: QueryConditions, operation: string, admit: () => boolean) => Promise<string[]>,
    changed: (state: QueryState) => void, newOperation: () => string, debounce: number = 200) {
    this.request = request; this.changed = changed; this.newOperation = newOperation; this.debounce = debounce;
  }

  select(conditions: QueryConditions, deferred: boolean = false): void {
    if (this.disposed) { return; }
    const previous = this.conditions;
    const sameView = previous !== undefined && previous.scope === conditions.scope &&
      previous.readOnly === conditions.readOnly && previous.section === conditions.section &&
      previous.filter === conditions.filter && previous.text === conditions.text && previous.sort === conditions.sort;
    if (sameView && previous !== undefined && previous.generation === conditions.generation && this.deferred === deferred) { return; }
    const retain = sameView && !deferred && (this.state.phase === 'ready' || this.state.refreshing);
    const ids = retain ? this.state.ids : [];
    const typing = previous !== undefined && previous.text !== conditions.text;
    if (previous?.generation !== conditions.generation || previous?.scope !== conditions.scope ||
      previous?.readOnly !== conditions.readOnly) {
      this.completed.clear();
    }
    this.reset();
    // Own a snapshot so caller changes cannot alter an issued proposal.
    this.conditions = new QueryConditions();
    this.conditions.generation = conditions.generation;
    this.conditions.scope = conditions.scope;
    this.conditions.readOnly = conditions.readOnly;
    this.conditions.section = conditions.section; this.conditions.filter = conditions.filter;
    this.conditions.text = conditions.text; this.conditions.sort = conditions.sort;
    this.deferred = deferred;
    this.state.phase = 'loading'; this.state.ids = ids; this.state.refreshing = retain;
    this.changed(this.state);
    if (!deferred) { this.schedule(typing ? this.debounce : 0); }
  }
  retry(): void {
    if (this.disposed || this.state.phase !== 'failed' || this.conditions === undefined) { return; }
    if (this.state.terminal) { this.operation = ''; }
    this.serial++; this.state = new QueryState(); this.state.phase = 'loading';
    this.changed(this.state); this.schedule(0);
  }
  invalidate(): void {
    this.completed.clear();
    this.reset(); this.changed(this.state);
  }
  dispose(): void {
    this.disposed = true; this.completed.clear(); this.reset();
  }
  private reset(): void {
    this.serial++;
    if (this.timer !== -1) { clearTimeout(this.timer); this.timer = -1; }
    this.conditions = undefined; this.deferred = false; this.due = false; this.state = new QueryState();
    this.operation = '';
  }
  private schedule(delay: number): void {
    this.timer = setTimeout(() => { this.timer = -1; this.due = true; this.drain(); }, delay);
  }
  private async drain(): Promise<void> {
    if (this.disposed || this.running || !this.due || this.conditions === undefined) { return; }
    const conditions = this.conditions, serial = this.serial;
    const key = JSON.stringify([conditions.section, conditions.filter, conditions.text, conditions.sort]);
    this.due = false; this.running = true;
    try {
      if (!conditions.readOnly && this.operation.length === 0) {
        this.operation = this.completed.get(key) ?? this.newOperation();
      }
      const operation = this.operation;
      // The shared native queue can still be waiting when the active permission changes.
      const ids = await this.request(conditions, operation, (): boolean => !this.disposed && serial === this.serial);
      if (!this.disposed && serial === this.serial) {
        if (!conditions.readOnly) {
          this.completed.delete(key);
          this.completed.set(key, operation);
          if (this.completed.size > 8) {
            const oldest = this.completed.keys().next();
            if (!oldest.done) { this.completed.delete(oldest.value); }
          }
        }
        this.state = new QueryState(); this.state.phase = 'ready'; this.state.ids = ids;
        this.changed(this.state);
      }
    } catch (error) {
      if (!this.disposed && serial === this.serial) {
        this.state = new QueryState(); this.state.phase = 'failed';
        if (error instanceof QueryFailure) {
          this.state.terminal = error.terminal; this.state.capacity = error.capacity;
          if (error.terminal) { this.completed.delete(key); }
        }
        this.state.error = String(error); this.changed(this.state);
      }
    } finally {
      this.running = false;
      if (!this.disposed) { this.drain(); }
    }
  }
}

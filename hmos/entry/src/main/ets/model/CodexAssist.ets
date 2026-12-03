import { util } from '@kit.ArkTS';
import { CodexFormat, CodexItem, CodexResponse, CodexRound, CodexCall } from './CodexResponse';
import { EndpointRecord } from './PluginEndpoints';
import { controlHttpTask, HttpTaskError, HttpTaskView, httpTaskPlugin, prepareHttpTask, submitHttpTask } from './PluginHttpTasks';
import { PluginEntry, PluginWorkbench } from './PluginWorkbench';
import { CardView, TaskView } from './Workbench';

export const codexPackage = 'codex-assist.morrowplugin';
export const codexPackageId = 'org.morrow.codex-assist';
export const codexPackageVersion = '0.4.0';
export const codexActions = ['codex.assist.ask', 'codex.assist.rewrite', 'codex.assist.breakdown', 'codex.assist.summarize'];

export interface CodexLink { id: string; title: string; source: string; }
export interface CodexTurn {
  number: number;
  question: string;
  action: string;
  references: CodexLink[];
  state: string;
  answer: string;
  error: string;
}
export interface CodexProposal { body?: string; todos?: string[]; }
export interface CodexConnection { reference: string; revision: string; model: string; format: CodexFormat; target: string; }
export interface CodexProvider { endpoint: EndpointRecord; transport: PluginEntry; revision: string; connection: CodexConnection; }
interface PromptLink { ref: string; title: string; }
interface RecentTurn { turn: number; question: string; answer: string; }
interface SessionPrompt {
  action: string;
  question: string;
  references: PromptLink[];
  turn_number: number;
  recent_turns: RecentTurn[];
  history_index?: string;
  question_ref?: string;
  question_characters?: number;
}
interface SessionPlan { instructions: string; input: SessionPrompt; }
interface ReadArgs { ref: string; offset: number; }
interface ReadPage { ref: string; text: string; next_offset: number | null; characters: number; }
interface ReadError { error: string; }
interface HistoryEntry { turn: number; question: string; }
interface HistoryPage { questions: HistoryEntry[]; next_offset: number | null; }
interface ReadParameter { type: string; minimum?: number; }
interface ReadProperties { ref: ReadParameter; offset: ReadParameter; }
interface ReadSchema { type: string; properties: ReadProperties; required: string[]; additionalProperties: boolean; }
interface ReadFunction { name: string; description: string; parameters: ReadSchema; }
interface ToolDefinition { type: string; name?: string; description?: string; parameters?: ReadSchema; function?: ReadFunction; }
interface CodexRequestBody {
  model: string;
  stream: boolean;
  store?: boolean;
  instructions?: string;
  input?: CodexItem[];
  messages?: CodexItem[];
  include?: string[];
  tools?: ToolDefinition[];
}
interface TaskText { text: string; completed: boolean | null; }
interface CardText { title: string; body: string; category: string; stage: string; tasks: TaskText[]; }
interface ProposalInput { action: string; text?: string; text_ref?: string; }
interface ProposalReply extends CodexProposal { body_ref?: string; }
type ReadCard = (id: string) => Promise<CardView | undefined>;

const encoder = new util.TextEncoder();
const readFunction: ReadFunction = {
  name: 'morrow_read', description: 'Read a page of the full question (question), a linked card (card:N), an earlier turn (turn:N), or the history index (history). Start at offset 0 and follow next_offset.',
  parameters: { type: 'object', properties: { ref: { type: 'string' }, offset: { type: 'integer', minimum: 0 } },
    required: ['ref', 'offset'], additionalProperties: false }
};

function byteLength(value: string): number { return encoder.encodeInto(value).length; }
function decode(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8', { fatal: true }).decodeWithStream(bytes, { stream: false });
}

export function codexTransport(endpoint: EndpointRecord, plugins: PluginEntry[]): PluginEntry | undefined {
  if (endpoint.policy.packageId !== 'org.example.morrow.http-forward' || !endpoint.policy.methods.includes('POST') ||
    (endpoint.usesCredential && Number(endpoint.credentialExpiresMs) <= Date.now())) { return undefined; }
  return httpTaskPlugin(endpoint, plugins);
}

export function validCodexConnection(value: CodexConnection): boolean {
  return (value.format === 'responses' || value.format === 'chat') && /^[a-f0-9]{64}$/.test(value.reference) &&
    /^[1-9]\d{0,19}$/.test(value.revision) && value.model.trim() === value.model && !!value.model &&
    !/[\x00-\x1f\x7f]/.test(value.model) && byteLength(value.model) <= 128 && value.target.length <= 1800 &&
    /^(?:\/[A-Za-z0-9._~-]+)+$/.test(value.target) && !/\/\.{1,2}(?:\/|$)/.test(value.target);
}

export function canAskCodex(action: string, count: number, question: string): boolean {
  if (!codexActions.includes(action) || count > 16 || !question.trim()) { return false; }
  if (action === 'codex.assist.summarize') { return count > 0; }
  return action === 'codex.assist.ask' || count === 1;
}

function recent(turns: CodexTurn[]): RecentTurn[] {
  const result: RecentTurn[] = [];
  let bytes = 0;
  for (let i = turns.length - 1; i >= 0; i--) {
    const turn = turns[i];
    if (turn.state !== 'complete') { continue; }
    const row: RecentTurn = { turn: turn.number, question: turn.question, answer: turn.answer };
    bytes += byteLength(JSON.stringify(row));
    if (bytes > 16000) { break; }
    result.push(row);
  }
  return result.reverse();
}

function prompt(turn: CodexTurn, history: CodexTurn[], maxRequestBytes: number): SessionPrompt {
  const value: SessionPrompt = { action: turn.action, question: turn.question,
    references: turn.references.map((item: CodexLink, index: number): PromptLink => ({ ref: 'card:' + (index + 1), title: item.title })),
    turn_number: turn.number, recent_turns: recent(history), history_index: history.length ? 'history' : undefined };
  if (byteLength(JSON.stringify(value)) > Math.floor(maxRequestBytes / 3)) {
    const chars = Array.from(value.question);
    value.question_ref = 'question';
    value.question_characters = chars.length;
    value.question = chars.length > 1800 ? chars.slice(0, 900).join('') + '\n[…]\n' + chars.slice(-900).join('') : value.question;
    value.recent_turns = [];
  }
  return value;
}

async function transform(library: PluginWorkbench, revision: string, entry: PluginEntry, action: string, value: string): Promise<string> {
  const handler = entry.handlers.find(item => item.name === action);
  if (!entry.enabled || !entry.runnable || !handler) { throw new Error('PluginSelectionChanged'); }
  return decode(await library.transformBytes(revision, entry, handler, encoder.encodeInto(value)));
}

export async function codexProposal(library: PluginWorkbench, revision: string, assistant: PluginEntry, turn: CodexTurn): Promise<CodexProposal> {
  if (turn.state !== 'complete') { throw new Error('CodexIncompleteResponse'); }
  const input: ProposalInput = { action: turn.action, text: turn.answer };
  if (byteLength(turn.answer) > 32768 && turn.action !== 'codex.assist.breakdown') { input.text_ref = 'full_reply'; input.text = undefined; }
  const value = JSON.parse(await transform(library, revision, assistant, 'codex.assist.proposal', JSON.stringify(input))) as ProposalReply;
  if (value.body_ref === 'full_reply' && input.text_ref === 'full_reply') { return { body: turn.answer.trim() }; }
  if (typeof value.body === 'string' && value.body.trim()) { return { body: value.body }; }
  if (Array.isArray(value.todos) && value.todos.length && value.todos.every((text: string): boolean => typeof text === 'string')) {
    return { todos: value.todos };
  }
  throw new Error('CodexIncompleteResponse');
}

function readError(message: string): string { const value: ReadError = { error: message }; return JSON.stringify(value); }

export class CodexTurnReader {
  private readonly counts: Map<string, number> = new Map();
  private readonly turn: CodexTurn;
  private readonly history: CodexTurn[];
  private readonly readCard: ReadCard;
  constructor(turn: CodexTurn, history: CodexTurn[], readCard: ReadCard) {
    this.turn = turn; this.history = history; this.readCard = readCard;
  }

  async read(call: CodexCall): Promise<string> {
    let args: ReadArgs;
    try { args = JSON.parse(call.arguments) as ReadArgs; } catch (_) { return readError('Invalid read arguments'); }
    if (!args || typeof args.ref !== 'string' || !Number.isSafeInteger(args.offset) || args.offset < 0) {
      return readError('Invalid read arguments');
    }
    const key = args.ref + '@' + args.offset;
    const count = (this.counts.get(key) ?? 0) + 1;
    if (count > 12) { throw new Error('CodexRepeatedRead'); }
    this.counts.set(key, count);
    const history = this.history.filter((turn: CodexTurn): boolean => turn.state === 'complete');
    if (args.ref === 'history') {
      const questions = history.slice(args.offset, args.offset + 24).map((turn: CodexTurn): HistoryEntry => ({
        turn: turn.number, question: Array.from(turn.question).slice(0, 120).join('') }));
      const next = args.offset + questions.length;
      const value: HistoryPage = { questions, next_offset: next < history.length ? next : null };
      return JSON.stringify(value);
    }
    let text = '';
    if (args.ref === 'question') { text = this.turn.question; }
    else if (/^turn:[1-9]\d*$/.test(args.ref)) {
      const turn = history.find((item: CodexTurn): boolean => item.number === Number(args.ref.slice(5)));
      if (!turn) { return readError('Turn is not available'); }
      const value: RecentTurn = { turn: turn.number, question: turn.question, answer: turn.answer };
      text = JSON.stringify(value);
    } else if (/^card:[1-9]\d*$/.test(args.ref)) {
      const reference = this.turn.references[Number(args.ref.slice(5)) - 1];
      if (!reference) { return readError('Card is not linked to this turn'); }
      const card = await this.readCard(reference.id);
      if (!card || card.id !== reference.id || card.deleted || card.source !== reference.source) { return readError('Card changed or unavailable'); }
      const value: CardText = { title: card.title, body: card.description, category: card.category, stage: card.stage,
        tasks: card.tasks.map((task: TaskView): TaskText => ({ text: task.text, completed: task.completion === 2 ? null : task.completion === 1 })) };
      text = JSON.stringify(value);
    } else { return readError('Unknown reference'); }
    const characters = Array.from(text);
    const next = args.offset + 2400;
    const value: ReadPage = { ref: args.ref, text: characters.slice(args.offset, next).join(''),
      next_offset: next < characters.length ? next : null, characters: characters.length };
    return JSON.stringify(value);
  }
}

function requestBody(connection: CodexConnection, plan: SessionPlan, items: CodexItem[], allowReads: boolean): string {
  const common: CodexRequestBody = { model: connection.model, stream: true };
  if (connection.format === 'chat') {
    common.messages = [{ role: 'system', content: plan.instructions }, ...items];
    if (allowReads) { common.tools = [{ type: 'function', function: readFunction }]; }
  } else {
    common.store = false; common.instructions = plan.instructions; common.input = items;
    if (allowReads) {
      common.include = ['reasoning.encrypted_content'];
      common.tools = [{ type: 'function', name: readFunction.name, description: readFunction.description,
        parameters: readFunction.parameters }];
    }
  }
  return JSON.stringify(common);
}

export class CodexRun {
  private stopped: boolean = false;
  private submission: string = '';
  private cancelSent: boolean = false;
  private readonly provider: CodexProvider;
  private readonly current: () => boolean;
  constructor(provider: CodexProvider, current: () => boolean) { this.provider = provider; this.current = current; }

  stop(): void { this.stopped = true; }
  cancelled(): boolean { return this.stopped; }
  private check(): void { if (this.stopped || !this.current()) { throw new Error('CodexStopped'); } }

  async run(library: PluginWorkbench, assistant: PluginEntry, turn: CodexTurn, history: CodexTurn[],
    readCard: ReadCard, preview: (value: string) => void): Promise<string> {
    const provider = this.provider;
    const limit = provider.endpoint.policy.maxRequestBytes;
    const source = prompt(turn, history, limit);
    const plan = JSON.parse(await transform(library, provider.revision, assistant, 'codex.assist.session',
      JSON.stringify(source))) as SessionPlan;
    if (!plan || typeof plan.instructions !== 'string' || !plan.input) { throw new Error('CodexIncompleteResponse'); }
    const reader = new CodexTurnReader(turn, history, readCard);
    const allowReads = source.references.length > 0 || history.length > 0 || !!source.question_ref;
    const items: CodexItem[] = [{ role: 'user', content: JSON.stringify(plan.input) }];
    const groups: CodexItem[][] = [];
    let prefix = '';
    for (;;) {
      this.check();
      let body = requestBody(provider.connection, plan, items.concat(groups.flat()), allowReads);
      while (byteLength(body) > limit && groups.length > 1) {
        groups.shift();
        body = requestBody(provider.connection, plan, items.concat(groups.flat()), allowReads);
      }
      if (byteLength(body) > limit) { throw new Error('CodexRequestTooLarge'); }
      const round = await this.exchange(body, allowReads, (value: string): void => preview(prefix + value));
      this.check();
      if (!round.calls.length) { return prefix + round.text; }
      if (round.text) { prefix += round.text + '\n\n'; }
      const group = round.replay.slice();
      for (const tool of round.calls) {
        this.check();
        const output = await reader.read(tool);
        this.check();
        group.push(provider.connection.format === 'chat' ? { role: 'tool', tool_call_id: tool.id, content: output } :
          { type: 'function_call_output', call_id: tool.id, output });
      }
      groups.push(group);
    }
  }

  private async exchange(body: string, allowReads: boolean, preview: (value: string) => void): Promise<CodexRound> {
    const provider = this.provider;
    const timeout = Math.min(30000, provider.endpoint.policy.timeoutMs);
    const command = prepareHttpTask(provider.revision, provider.transport, provider.endpoint, 'POST', provider.connection.target,
      'Content-Type: application/json\nAccept: text/event-stream', body, false, timeout.toString());
    const status = await controlHttpTask('plugin_http_status');
    if (status.job || status.otherSession) { throw new Error('PluginHttpJobActive'); }
    this.check();
    const submission = command.plugin.httpTask.submission!;
    this.submission = submission;
    this.cancelSent = false;
    const deadline = Date.now() + timeout + 5000;
    const stream = new CodexResponse(provider.connection.format, allowReads);
    const decoder = util.TextDecoder.create('utf-8', { fatal: true });
    let offset = 0;
    try {
      let view: HttpTaskView;
      try { view = await submitHttpTask(command); }
      catch (error) {
        if (!(error as HttpTaskError).uncertain) { throw error as Error; }
        view = await controlHttpTask('plugin_http_status', submission);
      }
      for (;;) {
        if (view.job?.submission !== submission) { throw new Error('CodexUnconfirmedRequest'); }
        if (view.job.state === 'ready') { break; }
        if (Date.now() >= deadline) { throw new Error('CodexUnconfirmedRequest'); }
        if (this.stopped || !this.current()) { await this.cancel(); }
        const chunk = view.preview;
        if (chunk && !this.stopped && this.current()) {
          try {
            const bytes = new util.Base64Helper().decodeSync(chunk.bytes);
            if (bytes.length === chunk.nextOffset - offset) {
              offset = chunk.nextOffset;
              preview(stream.push(decoder.decodeWithStream(bytes, { stream: true })));
            }
          } catch (_) { offset = 65536; }
        }
        await new Promise<void>((resolve: () => void): void => { setTimeout(resolve, 80); });
        view = await controlHttpTask('plugin_http_status', submission, offset);
      }
      this.check();
      if (view.job.status !== 'completed' || view.job.httpStatus < 200 || view.job.httpStatus >= 300) {
        throw new Error('CodexRequestFailed');
      }
      const value = (await controlHttpTask('plugin_http_read', submission)).result!;
      this.check();
      if (value.encoding !== 'text' || byteLength(value.body) !== value.bodyBytes ||
        value.bodyBytes > provider.endpoint.policy.maxResponseBytes || !value.headers.some(header =>
          header.name.toLowerCase() === 'content-type' && header.encoding === 'text' &&
          header.value.split(';')[0].trim().toLowerCase() === 'text/event-stream')) { throw new Error('CodexIncompleteResponse'); }
      const complete = new CodexResponse(provider.connection.format, allowReads);
      complete.push(value.body);
      return complete.finish();
    } finally { await this.release(submission); }
  }

  private async cancel(): Promise<void> {
    if (this.submission && !this.cancelSent) {
      this.cancelSent = true;
      await controlHttpTask('plugin_http_cancel', this.submission);
    }
  }

  private async release(submission: string): Promise<void> {
    try {
      let view = await controlHttpTask('plugin_http_status', submission);
      if (view.job?.submission !== submission) { return; }
      if (view.job.state !== 'ready') { await this.cancel(); }
      for (let attempt = 0; attempt < 24 && view.job?.submission === submission; attempt++) {
        if (view.job.state === 'ready') { await controlHttpTask('plugin_http_acknowledge', submission); return; }
        await new Promise<void>((resolve: () => void): void => { setTimeout(resolve, 80); });
        view = await controlHttpTask('plugin_http_status', submission);
      }
    } catch (_) { /* Leave the original task in the HTTP task panel for inspection. */ }
    finally { if (this.submission === submission) { this.submission = ''; } }
  }
}

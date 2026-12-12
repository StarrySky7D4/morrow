import { util } from '@kit.ArkTS';
import { CodexFormat, CodexItem, CodexPart, CodexResponse, CodexRound, CodexCall } from './CodexResponse';
import { ReadCodexAttachment, CodexAttachmentPage } from './CodexAttachment';
import { codexModelsTarget, parseCodexModelList, validCodexModelId, validCodexTarget } from './CodexModels';
import { scalarPrefix } from './CodexText';
import { AssetView } from './Attachments';
import { EndpointRecord } from './PluginEndpoints';
import { controlHttpTask, HttpTaskError, HttpTaskResult, HttpTaskView, httpTaskPlugin, prepareHttpTask, submitHttpTask } from './PluginHttpTasks';
import { PluginEntry, PluginWorkbench } from './PluginWorkbench';
import { CardView, TaskView } from './Workbench';

export const codexPackage = 'codex-assist.morrowplugin';
export const codexPackageId = 'org.morrow.codex-assist';
export const codexPackageVersion = '0.4.0';
export const codexActions = ['codex.assist.ask', 'codex.assist.rewrite', 'codex.assist.breakdown', 'codex.assist.summarize'];

export interface CodexReferenceChoice { id: string; title: string; }
export interface CodexLink extends CodexReferenceChoice { source: string; }
export interface CodexLinkRequest { readonly nonce: string; readonly link: CodexLink; }
export interface CodexTurn {
  number: number;
  question: string;
  action: string;
  references: CodexLink[];
  readSource?: string;
  state: string;
  answer: string;
  error: string;
}
export interface CodexProposal { body?: string; todos?: string[]; }
export function canReviewCodexOriginal(turn: CodexTurn): boolean {
  return turn.state === 'complete' && turn.references.length === 1 && !!turn.references[0].source &&
    turn.readSource === turn.references[0].source &&
    (turn.action === 'codex.assist.rewrite' || turn.action === 'codex.assist.breakdown');
}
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
interface AttachmentReference { ref: string; name: string; bytes: string; }
interface AttachmentResult {
  ref: string;
  name: string;
  text: string;
  next_offset: number | null;
  characters?: number;
  page?: number;
  pages?: number;
  text_preview_truncated?: boolean;
}
interface CodexReadResult { text: string; image?: string; }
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
interface CardText { title: string; attachments?: AttachmentReference[]; body: string; category: string; stage: string; tasks: TaskText[]; }
interface ProposalInput { action: string; text?: string; text_ref?: string; }
interface ProposalReply extends CodexProposal { body_ref?: string; }
export type ReadCard = (id: string) => Promise<CardView | undefined>;

export async function readCodexLinks(links: CodexLink[], readCard: ReadCard, untitled: string,
  current: () => boolean): Promise<CodexLink[] | undefined> {
  const ids = links.map((link: CodexLink): string => link.id);
  const result: CodexLink[] = [];
  for (const id of ids) {
    if (!current()) { return undefined; }
    const card = await readCard(id);
    if (!current()) { return undefined; }
    if (!card || card.id !== id || card.deleted || !card.source) { throw new Error('CodexReferenceUnavailable'); }
    result.push({ id, title: card.title || untitled, source: card.source });
  }
  return result;
}

const encoder = new util.TextEncoder();
const readFunction: ReadFunction = {
  name: 'morrow_read', description: 'Read a page of the full question (question), a linked card (card:N), an attachment listed on that card (card:N/attachment:M), an earlier turn (turn:N), or the history index (history). Start at offset 0 and follow next_offset for further text or PDF pages. Image reads return the actual image.',
  parameters: { type: 'object', properties: { ref: { type: 'string' }, offset: { type: 'integer', minimum: 0 } },
    required: ['ref', 'offset'], additionalProperties: false }
};

function byteLength(value: string): number { return encoder.encodeInto(value).length; }
function decode(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8', { fatal: true }).decodeWithStream(bytes, { stream: false });
}

export const codexTransportId: string = 'org.example.morrow.http-forward';

export function codexTransport(endpoint: EndpointRecord, plugins: PluginEntry[]): PluginEntry | undefined {
  if (endpoint.policy.packageId !== codexTransportId || !endpoint.policy.methods.includes('POST') ||
    (endpoint.usesCredential && Number(endpoint.credentialExpiresMs) <= Date.now())) { return undefined; }
  return httpTaskPlugin(endpoint, plugins);
}

export function validCodexConnection(value: CodexConnection): boolean {
  return (value.format === 'responses' || value.format === 'chat') && /^[a-f0-9]{64}$/.test(value.reference) &&
    /^[1-9]\d{0,19}$/.test(value.revision) && validCodexModelId(value.model) && validCodexTarget(value.target);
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
    const length = scalarPrefix(value.question, value.question.length).characters;
    value.question_ref = 'question';
    value.question_characters = length;
    if (length > 1800) {
      const head = scalarPrefix(value.question, 900).end;
      const tail = scalarPrefix(value.question, length - 900).end;
      value.question = value.question.slice(0, head) + '\n[…]\n' + value.question.slice(tail);
    }
    value.recent_turns = [];
  }
  return value;
}

async function transform(library: PluginWorkbench, revision: string, entry: PluginEntry, action: string, value: string): Promise<string> {
  const handler = entry.handlers.find(item => item.name === action);
  if (!entry.enabled || !entry.runnable || !handler) { throw new Error('PluginSelectionChanged'); }
  return decode(await library.transformBytes(revision, entry, handler, encoder.encodeInto(value)));
}

function proposalText(text: string, limit: number): boolean {
  return typeof text === 'string' && !!text.trim() && !text.includes('\u0000') && byteLength(text) <= limit;
}

export async function codexProposal(library: PluginWorkbench, revision: string, assistant: PluginEntry, turn: CodexTurn): Promise<CodexProposal> {
  if (turn.state !== 'complete' || !turn.answer.trim() || turn.answer.includes('\u0000')) {
    throw new Error('CodexIncompleteResponse');
  }
  const breakdown = turn.action === 'codex.assist.breakdown';
  // Keep the original text outside the bounded guest input, even when JSON escaping expands it.
  const large = !breakdown && byteLength(turn.answer) > 8192;
  const input: ProposalInput = large ? { action: turn.action, text_ref: 'full_reply' } : { action: turn.action, text: turn.answer };
  const payload = JSON.stringify(input);
  if (byteLength(payload) > 65536) { throw new Error('CodexProposalTooLarge'); }
  const result = await transform(library, revision, assistant, 'codex.assist.proposal', payload);
  let value: ProposalReply;
  try { value = JSON.parse(result) as ProposalReply; }
  catch (_) { throw new Error('CodexIncompleteResponse'); }
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.keys(value).length !== 1) {
    throw new Error('CodexIncompleteResponse');
  }
  if (breakdown) {
    if (Array.isArray(value?.todos) && value.todos.length > 0 && value.todos.length <= 64 &&
      value.todos.every((text: string): boolean => proposalText(text, 512))) {
      return { todos: value.todos };
    }
  } else {
    if (large && value.body_ref === 'full_reply') { return { body: turn.answer.trim() }; }
    if (value.body !== undefined && proposalText(value.body, 32768)) { return { body: value.body }; }
  }
  throw new Error('CodexIncompleteResponse');
}

function readError(message: string): CodexReadResult {
  const value: ReadError = { error: message };
  return { text: JSON.stringify(value) };
}

export class CodexTurnReader {
  private source?: string;
  get readSource(): string | undefined { return this.source; }
  private readonly counts: Map<string, number> = new Map();
  private readonly turn: CodexTurn;
  private readonly history: CodexTurn[];
  private readonly readCard: ReadCard;
  private readonly attachment?: ReadCodexAttachment;
  constructor(turn: CodexTurn, history: CodexTurn[], readCard: ReadCard, attachment?: ReadCodexAttachment) {
    this.turn = turn; this.history = history; this.readCard = readCard; this.attachment = attachment;
  }

  async read(call: CodexCall, imageBudget: number = 14000): Promise<CodexReadResult> {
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
        turn: turn.number, question: turn.question.slice(0, scalarPrefix(turn.question, 120).end) }));
      const next = args.offset + questions.length;
      const value: HistoryPage = { questions, next_offset: next < history.length ? next : null };
      return { text: JSON.stringify(value) };
    }
    let text = '';
    let cardSource: string | undefined;
    if (args.ref === 'question') { text = this.turn.question; }
    else if (/^turn:[1-9]\d*$/.test(args.ref)) {
      const turn = history.find((item: CodexTurn): boolean => item.number === Number(args.ref.slice(5)));
      if (!turn) { return readError('Turn is not available'); }
      const value: RecentTurn = { turn: turn.number, question: turn.question, answer: turn.answer };
      text = JSON.stringify(value);
    } else {
      const target = /^card:([1-9]\d*)(?:\/attachment:([1-9]\d*))?$/.exec(args.ref);
      if (!target) { return readError('Unknown reference'); }
      const reference = this.turn.references[Number(target[1]) - 1];
      if (!reference) { return readError('Card is not linked to this turn'); }
      const card = await this.readCard(reference.id);
      if (!card || card.id !== reference.id || card.deleted || card.source !== reference.source) { return readError('Card changed or unavailable'); }
      const assets = card.assets ?? [];
      if (target[2]) { return this.readAsset(card, assets[Number(target[2]) - 1], args, imageBudget); }
      // Match Flutter's paged JSON order so long bodies do not hide attachment handles.
      cardSource = card.source;
      const value: CardText = { title: card.title,
        attachments: assets.length ? assets.map((asset: AssetView, index: number): AttachmentReference => ({
          ref: args.ref + '/attachment:' + (index + 1), name: asset.name, bytes: asset.byte_length
        })) : undefined,
        body: card.description, category: card.category, stage: card.stage,
        tasks: card.tasks.map((task: TaskView): TaskText => ({ text: task.text, completed: task.completion === 2 ? null : task.completion === 1 })) };
      text = JSON.stringify(value);
    }
    const start = scalarPrefix(text, args.offset);
    const page = scalarPrefix(text, 2400, start.end);
    if (cardSource && this.turn.references.length === 1 && page.characters > 0) { this.source = cardSource; }
    const rest = scalarPrefix(text, text.length, page.end);
    const next = start.characters + page.characters;
    const value: ReadPage = { ref: args.ref, text: text.slice(start.end, page.end),
      next_offset: page.end < text.length ? next : null, characters: next + rest.characters };
    return { text: JSON.stringify(value) };
  }

  private async readAsset(card: CardView, asset: AssetView | undefined, args: ReadArgs, budget: number): Promise<CodexReadResult> {
    if (!asset) { return readError('Attachment is not linked to this turn'); }
    if (!this.attachment) { return readError('Attachment is unavailable'); }
    try {
      const value: CodexAttachmentPage = await this.attachment(card, asset, args.offset, budget);
      const current = await this.readCard(card.id);
      if (!current || current.id !== card.id || current.source !== card.source || current.deleted ||
        !current.assets.some((item: AssetView): boolean => item.id === asset.id && item.sha256 === asset.sha256 &&
          item.byte_length === asset.byte_length && item.name === asset.name)) { return readError('Attachment changed during this turn'); }
      const result: AttachmentResult = { ref: args.ref, name: asset.name, text: value.text, characters: value.characters,
        next_offset: value.next_offset, pages: value.pages, page: value.pages === undefined ? undefined : args.offset + 1,
        text_preview_truncated: value.text_preview_truncated || undefined };
      if (this.turn.references.length === 1 && (value.text || value.image)) { this.source = current.source; }
      return { text: JSON.stringify(result), image: value.image };
    } catch (error) {
      switch ((error as Error).message) {
        case 'CodexAttachmentTextUnsupported': return readError('Use text, an image, PDF or an Open XML/ODF document for this attachment');
        case 'CodexAttachmentImageOffset': return readError('Image offset must be zero');
        case 'CodexAttachmentPdfPageInvalid': return readError('PDF page is outside the document');
        case 'CodexAttachmentImageBudget': return readError('Image exceeds the approved connection budget');
        default: return readError('Attachment is unavailable or could not be decoded');
      }
    }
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

function requestError(status: string | null, code: number): string {
  if (status === 'outcome-unknown') { return 'CodexUnconfirmedRequest'; }
  if (status === 'denied' || status === 'expired' || status === 'revoked') { return 'CodexConnectionChanged'; }
  if (status !== 'completed' || !Number.isInteger(code)) { return 'CodexRequestFailed'; }
  if (code === 401 || code === 403) { return 'CodexAuthenticationFailed'; }
  if (code === 404) { return 'CodexEndpointNotFound'; }
  if (code === 429) { return 'CodexRateLimited'; }
  if (code >= 500 && code < 600) { return 'CodexServiceUnavailable'; }
  return 'CodexRequestFailed';
}

export class CodexRun {
  private source?: string;
  get readSource(): string | undefined { return this.source; }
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
    readCard: ReadCard, preview: (value: string) => void, attachment?: ReadCodexAttachment): Promise<string> {
    this.source = undefined;
    const provider = this.provider;
    const limit = provider.endpoint.policy.maxRequestBytes;
    const source = prompt(turn, history, limit);
    const plan = JSON.parse(await transform(library, provider.revision, assistant, 'codex.assist.session',
      JSON.stringify(source))) as SessionPlan;
    if (!plan || typeof plan.instructions !== 'string' || !plan.input) { throw new Error('CodexIncompleteResponse'); }
    const reader = new CodexTurnReader(turn, history, readCard, attachment);
    const allowReads = source.references.length > 0 || history.length > 0 || !!source.question_ref;
    const items: CodexItem[] = [{ role: 'user', content: JSON.stringify(plan.input) }];
    const groups: CodexItem[][] = [];
    let prefix = '';
    for (;;) {
      this.check();
      let body = requestBody(provider.connection, plan, items.concat(groups.flat()), allowReads);
      while (byteLength(body) > limit && groups.length > 1) {
        groups.shift();
        if (items.length === 1) {
          items.push({ role: 'user', content: 'Earlier reference lookups in this turn are available again through morrow_read.' });
        }
        body = requestBody(provider.connection, plan, items.concat(groups.flat()), allowReads);
      }
      if (byteLength(body) > limit) { throw new Error('CodexRequestTooLarge'); }
      const round = await this.exchange(body, allowReads, (value: string): void => preview(prefix + value));
      this.check();
      if (!round.calls.length) {
        this.source = reader.readSource;
        return prefix + round.text;
      }
      if (round.text) { prefix += round.text + '\n\n'; }
      const group = round.replay.slice();
      const images: CodexItem[] = [];
      const imageBudget = Math.floor(Math.min(14000, limit / 3) / round.calls.length);
      for (const tool of round.calls) {
        this.check();
        const output = await reader.read(tool, imageBudget);
        this.check();
        if (provider.connection.format === 'chat') {
          group.push({ role: 'tool', tool_call_id: tool.id, content: output.text });
          if (output.image) {
            images.push({ role: 'user', content: [{ type: 'text', text: 'Image returned for reference lookup ' + tool.id },
              { type: 'image_url', image_url: { url: output.image } }] });
          }
        } else {
          const content: string | CodexPart[] = output.image ? [{ type: 'input_text', text: output.text },
            { type: 'input_image', image_url: output.image }] : output.text;
          group.push({ type: 'function_call_output', call_id: tool.id, output: content });
        }
      }
      groups.push(group.concat(images));
    }
  }

  async listModels(): Promise<string[]> {
    const connection = this.provider.connection;
    const endpoint = this.provider.endpoint;
    const target = codexModelsTarget(connection.target, connection.format);
    if (!target || connection.reference !== endpoint.reference || connection.revision !== endpoint.revision ||
      !endpoint.policy.methods.includes('GET') || !codexTransport(endpoint, [this.provider.transport])) {
      throw new Error('CodexModelListUnavailable');
    }
    const result = await this.request('GET', target, '', 'application/json');
    this.check();
    return parseCodexModelList(result.body);
  }

  private async exchange(body: string, allowReads: boolean, preview: (value: string) => void): Promise<CodexRound> {
    const format = this.provider.connection.format;
    const stream = new CodexResponse(format, allowReads);
    const value = await this.request('POST', this.provider.connection.target, body, 'text/event-stream',
      (chunk: string): void => preview(stream.push(chunk)));
    this.check();
    const complete = new CodexResponse(format, allowReads);
    complete.push(value.body);
    return complete.finish();
  }

  private async request(method: string, target: string, body: string, accept: string,
    preview?: (value: string) => void): Promise<HttpTaskResult> {
    const provider = this.provider;
    const timeout = Math.min(30000, provider.endpoint.policy.timeoutMs);
    const headers = (method === 'POST' ? 'Content-Type: application/json\n' : '') + 'Accept: ' + accept;
    const command = prepareHttpTask(provider.revision, provider.transport, provider.endpoint, method, target, headers, body, false, timeout.toString());
    const status = await controlHttpTask('plugin_http_status');
    if (status.job || status.otherSession) { throw new Error('PluginHttpJobActive'); }
    this.check();
    const submission = command.plugin.httpTask.submission!;
    this.submission = submission;
    this.cancelSent = false;
    const deadline = Date.now() + timeout + 5000;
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
        if (preview && chunk && !this.stopped && this.current()) {
          try {
            const bytes = new util.Base64Helper().decodeSync(chunk.bytes);
            if (bytes.length === chunk.nextOffset - offset) {
              offset = chunk.nextOffset;
              preview(decoder.decodeWithStream(bytes, { stream: true }));
            }
          } catch (_) { offset = 65536; }
        }
        await new Promise<void>((resolve: () => void): void => { setTimeout(resolve, 80); });
        view = await controlHttpTask('plugin_http_status', submission, preview ? offset : undefined);
      }
      this.check();
      if (view.job.status !== 'completed' || !Number.isInteger(view.job.httpStatus) ||
        view.job.httpStatus < 200 || view.job.httpStatus >= 300) {
        throw new Error(requestError(view.job.status, view.job.httpStatus));
      }
      const value = (await controlHttpTask('plugin_http_read', submission)).result!;
      this.check();
      if (!Array.isArray(value.headers) || !value.headers.some(header => header.name.toLowerCase() === 'content-type' &&
        header.encoding === 'text' && header.value.split(';')[0].trim().toLowerCase() === accept) ||
        value.encoding !== 'text' || byteLength(value.body) !== value.bodyBytes ||
        value.bodyBytes > provider.endpoint.policy.maxResponseBytes) { throw new Error('CodexIncompleteResponse'); }
      return value;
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

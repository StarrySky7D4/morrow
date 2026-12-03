export type CodexFormat = 'responses' | 'chat';

interface CodexImageUrl { url: string; }
export interface CodexPart { type: string; text?: string; image_url?: string | CodexImageUrl; }
interface CodexFunction { name: string; arguments: string; }
interface ChatTool { index?: number; id?: string; type?: string; function?: CodexFunction; }
export interface CodexItem {
  type?: string;
  role?: string;
  content?: string | CodexPart[] | null;
  reasoning_content?: string;
  call_id?: string;
  name?: string;
  arguments?: string;
  output?: string | CodexPart[];
  tool_call_id?: string;
  tool_calls?: ChatTool[];
}
export interface CodexCall { id: string; name: string; arguments: string; }
export interface CodexRound { text: string; calls: CodexCall[]; replay: CodexItem[]; }
interface ResponsesCompletion { id: string; status: string; output: CodexItem[]; }
interface ResponsesEvent { type: string; delta?: string; response?: ResponsesCompletion; }
interface ChatChoice { index: number; delta: CodexItem; finish_reason?: string | null; }
interface ChatEvent { id: string; choices: ChatChoice[]; error?: Object; usage?: Object; }

// Port of Flutter's CodexResponseStream. A preview is provisional until the
// original stream confirms completion with a complete message or a chat stop.
export class CodexResponse {
  private line: string = '';
  private data: string[] = [];
  private event: string = '';
  private afterCr: boolean = false;
  private ended: boolean = false;
  private identity: string = '';
  private text: string = '';
  private reasoning: string = '';
  private completed?: CodexRound;
  private readonly chatCalls: Map<number, CodexCall> = new Map();
  private readonly format: CodexFormat;
  private readonly allowReads: boolean;

  constructor(format: CodexFormat, allowReads: boolean) { this.format = format; this.allowReads = allowReads; }

  push(value: string): string {
    for (const char of value) {
      if (this.afterCr && char === '\n') { this.afterCr = false; continue; }
      this.afterCr = char === '\r';
      if (char === '\n' || char === '\r') { this.acceptLine(this.line); this.line = ''; }
      else { this.line += char; }
    }
    return this.completed?.text ?? this.text;
  }

  finish(): CodexRound {
    if (this.line || this.data.length || !this.completed) { throw new Error('CodexIncompleteResponse'); }
    return this.completed;
  }

  private acceptLine(line: string): void {
    if (!line) {
      if (this.data.length) { this.dispatch(this.data.join('\n')); }
      this.data = [];
      this.event = '';
      return;
    }
    const colon = line.indexOf(':');
    const field = colon === -1 ? line : line.slice(0, colon);
    const raw = colon === -1 ? '' : line.slice(colon + 1);
    const value = raw.startsWith(' ') ? raw.slice(1) : raw;
    if (field === 'data') { this.data.push(value); }
    if (field === 'event') { this.event = value; }
  }

  private dispatch(data: string): void {
    if (this.ended) { throw new Error('CodexIncompleteResponse'); }
    if (data === '[DONE]') {
      if (!this.completed) { throw new Error('CodexIncompleteResponse'); }
      this.ended = true;
      return;
    }
    if (this.format === 'chat') { this.chat(JSON.parse(data) as ChatEvent); }
    else { this.responses(JSON.parse(data) as ResponsesEvent); }
  }

  private checkIdentity(id: string): void {
    if (!id || (this.identity && this.identity !== id)) { throw new Error('CodexIncompleteResponse'); }
    this.identity = id;
  }

  private checkCalls(calls: CodexCall[]): void {
    const seen = new Set<string>();
    for (const call of calls) {
      if (!this.allowReads || typeof call.id !== 'string' || !call.id || seen.has(call.id) ||
        call.name !== 'morrow_read' || typeof call.arguments !== 'string') { throw new Error('CodexUnexpectedTool'); }
      seen.add(call.id);
    }
  }

  private responses(value: ResponsesEvent): void {
    if (!value || typeof value.type !== 'string' || this.completed ||
      (this.event && this.event !== 'message' && this.event !== value.type)) { throw new Error('CodexIncompleteResponse'); }
    if (typeof value.response?.id === 'string') { this.checkIdentity(value.response.id); }
    if (['error', 'response.failed', 'response.incomplete'].includes(value.type)) { throw new Error('CodexIncompleteResponse'); }
    if (value.type === 'response.output_text.delta') {
      if (typeof value.delta !== 'string') { throw new Error('CodexIncompleteResponse'); }
      this.text += value.delta;
    }
    if (value.type !== 'response.completed') { return; }
    const response = value.response;
    if (response?.status !== 'completed' || !Array.isArray(response.output)) { throw new Error('CodexIncompleteResponse'); }
    let text = '';
    const calls: CodexCall[] = [];
    const replay: CodexItem[] = [];
    for (const item of response.output) {
      if (!item || typeof item.type !== 'string') { throw new Error('CodexIncompleteResponse'); }
      if (['message', 'reasoning', 'function_call'].includes(item.type)) { replay.push(item); }
      if (item.type === 'function_call') { calls.push({ id: item.call_id!, name: item.name!, arguments: item.arguments! }); }
      if (item.type !== 'message' || item.role !== 'assistant') { continue; }
      if (!Array.isArray(item.content)) { throw new Error('CodexIncompleteResponse'); }
      for (const part of item.content) {
        if (part?.type === 'output_text' && typeof part.text === 'string') { text += part.text; }
      }
    }
    this.checkCalls(calls);
    if ((!text.trim() && !calls.length) || (this.text && this.text !== text)) { throw new Error('CodexIncompleteResponse'); }
    this.completed = { text, calls, replay };
  }

  private chat(value: ChatEvent): void {
    if (!value || value.error || typeof value.id !== 'string' || !Array.isArray(value.choices)) {
      throw new Error('CodexIncompleteResponse');
    }
    this.checkIdentity(value.id);
    if (!value.choices.length && value.usage) { return; }
    const choice = value.choices[0];
    const delta = choice?.delta;
    if (this.completed || value.choices.length !== 1 || choice.index !== 0 || !delta ||
      (delta.role && delta.role !== 'assistant') || (delta.content != null && typeof delta.content !== 'string')) {
      throw new Error('CodexIncompleteResponse');
    }
    if (typeof delta.content === 'string') { this.text += delta.content; }
    if (typeof delta.reasoning_content === 'string') { this.reasoning += delta.reasoning_content; }
    if (delta.tool_calls != null) {
      if (!this.allowReads || !Array.isArray(delta.tool_calls)) { throw new Error('CodexUnexpectedTool'); }
      for (const item of delta.tool_calls) { this.appendChatCall(item); }
    }
    if (!choice.finish_reason) { return; }
    if (choice.finish_reason === 'stop' && this.text.trim() && !this.chatCalls.size) {
      this.completed = { text: this.text, calls: [], replay: [] };
      return;
    }
    if (choice.finish_reason !== 'tool_calls' || !this.chatCalls.size) { throw new Error('CodexIncompleteResponse'); }
    const calls = Array.from(this.chatCalls.keys()).sort((a: number, b: number): number => a - b)
      .map((index: number): CodexCall => this.chatCalls.get(index)!);
    this.checkCalls(calls);
    const toolCalls = calls.map((call: CodexCall): ChatTool => ({ id: call.id, type: 'function',
      function: { name: call.name, arguments: call.arguments } }));
    const replay: CodexItem = { role: 'assistant', content: this.text || null, tool_calls: toolCalls,
      reasoning_content: this.reasoning || undefined };
    this.completed = { text: this.text, calls, replay: [replay] };
  }

  private appendChatCall(item: ChatTool): void {
    const index = item?.index;
    if (index === undefined || !Number.isInteger(index) || index < 0 || index > 63) { throw new Error('CodexUnexpectedTool'); }
    const call: CodexCall = this.chatCalls.get(index) ?? { id: '', name: '', arguments: '' };
    if (item.id && call.id && item.id !== call.id) { throw new Error('CodexUnexpectedTool'); }
    call.id = item.id || call.id;
    if (typeof item.function?.name === 'string') { call.name += item.function.name; }
    if (typeof item.function?.arguments === 'string') { call.arguments += item.function.arguments; }
    this.chatCalls.set(index, call);
  }
}

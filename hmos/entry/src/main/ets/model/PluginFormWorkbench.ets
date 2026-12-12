import { util } from '@kit.ArkTS';
import { workbench } from './Workbench';

interface FormNode {
  id: string;
  parent: string;
  kind: string;
  label: string;
  text: string;
  action: string;
  enabled: boolean;
  checked: boolean;
  maxBytes: number;
  tone: string;
}

interface FormFailure { kind: string; message: string; }
interface FormReply {
  view: string;
  generation: string;
  revision: string;
  serial: string;
  nodes: FormNode[] | null;
  failure: FormFailure | null;
}

interface FormHandle { view: string; generation: string; }
interface FormEvent {
  view: string;
  generation: string;
  revision: string;
  serial: string;
  node: string;
  action: string;
  kind: string;
  text: string;
  checked: boolean;
}
interface PluginRequest { revision: string; id: string; digest: string; form?: FormHandle | FormEvent; }
interface Command { action: string; plugin: PluginRequest; }
interface FormBody { form?: FormReply; }
interface Reply { ok: boolean; plugin?: FormBody; }
interface Intent { id: string; action: string; kind: string; text: string; checked: boolean; }

@Observed
export class PluginFormNode {
  readonly id: string;
  readonly kind: string;
  label: string = '';
  text: string = '';
  action: string = '';
  enabled: boolean = false;
  checked: boolean = false;
  maxBytes: number = 0;
  tone: string = 'normal';
  children: PluginFormNode[] = [];

  constructor(id: string, kind: string) {
    this.id = id;
    this.kind = kind;
  }

  update(node: FormNode, text: string): void {
    this.label = node.label;
    this.text = text;
    this.action = node.action;
    this.enabled = node.enabled;
    this.checked = node.checked;
    this.maxBytes = node.maxBytes;
    this.tone = node.tone;
  }
}

export class PluginFormView {
  root?: PluginFormNode;
  canEdit: boolean = false;
  actionsEnabled: boolean = false;
  busy: boolean = true;
  problem: string = '';
  message: string = '';
}

const formTextBudget: number = 32768;
const maxCounter: bigint = BigInt('18446744073709551615');

function nextCounter(value: string): string { return (BigInt(value) + BigInt(1)).toString(); }

function counter(value: string): boolean {
  return /^(0|[1-9][0-9]{0,19})$/.test(value) && BigInt(value) <= maxCounter;
}

export function validPluginFormText(value: string, maximum: number): boolean {
  return !/[\u0000-\u0008\u000b-\u001f\u007f-\u009f]/.test(value) && new util.TextEncoder().encodeInto(value).length <= maximum;
}

export class PluginFormWorkbench {
  private readonly id: string;
  private readonly digest: string;
  private readonly catalogRevision: string;
  private readonly changed: (view: PluginFormView) => void;
  private readonly builtinScope?: string;
  private opening?: Promise<void>;
  private closing?: Promise<void>;
  private document: FormNode[] = [];
  private rendered: Map<string, PluginFormNode> = new Map();
  private drafts: Map<string, Intent> = new Map();
  private pending: Map<string, Intent> = new Map();
  private view: string = '';
  private generation: string = '0';
  private revision: string = '0';
  private serial: string = '0';
  private phase: string = 'opening';
  private problem: string = '';
  private message: string = '';
  private disposed: boolean = false;

  constructor(id: string, digest: string, revision: string, changed: (view: PluginFormView) => void,
    builtinScope?: string) {
    this.id = id;
    this.digest = digest;
    this.catalogRevision = revision;
    this.changed = changed;
    this.builtinScope = builtinScope;
  }

  private async call(operation: string, form?: FormHandle | FormEvent): Promise<FormReply | undefined> {
    const action = (this.builtinScope === undefined ? 'plugin_ui_' : 'builtin_ui_') + operation;
    const command: Command = { action, plugin: { id: this.id, digest: this.digest, revision: this.catalogRevision, form } };
    const reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command), this.builtinScope,
      (): boolean => operation === 'close' || !this.disposed)) as Reply;
    if (!reply.ok || !reply.plugin) { throw new Error('PluginFormUnavailable'); }
    return reply.plugin.form;
  }

  open(): Promise<void> {
    if (!this.opening && !this.disposed) { this.opening = this.openSession(); }
    return this.opening ?? Promise.resolve();
  }

  private async openSession(): Promise<void> {
    try {
      const reply = await this.call('open');
      if (!reply) { throw new Error('PluginFormUnavailable'); }
      if (this.disposed) {
        await this.release(reply.view, reply.generation);
        return;
      }
      this.apply(reply);
    } catch (_) { this.interrupt(); }
  }

  submit(id: string, action: string, kind: string, text: string, checked: boolean): void {
    if (this.disposed || (this.phase !== 'ready' && this.phase !== 'busy')) { return; }
    const intent: Intent = { id, action, kind, text, checked };
    if (!this.matches(intent)) { return; }
    if (kind === 'editText') {
      const draft = this.drafts.get(id);
      const node = this.document.find((item: FormNode): boolean => item.id === id);
      if ((draft?.text ?? node?.text) === text) { return; }
      if (!this.withinBudget(intent)) { this.rejectInput(); return; }
      this.drafts.set(id, intent);
      if (this.phase === 'busy') {
        this.pending.set(id, intent);
        this.publish();
        return;
      }
    }
    if (this.phase === 'ready') { this.send(intent); }
  }

  rejectInput(): void {
    this.problem = 'inputLimit';
    this.message = '';
    this.publish();
  }

  private matches(intent: Intent): boolean {
    const node = this.document.find((item: FormNode): boolean => item.id === intent.id);
    if (!node?.enabled || node.action !== intent.action) { return false; }
    switch (intent.kind) {
      case 'editText': return node.kind === 'textInput' && validPluginFormText(intent.text, node.maxBytes);
      case 'activate': return node.kind === 'button';
      case 'setToggle': return node.kind === 'toggle';
      default: return false;
    }
  }

  private withinBudget(intent: Intent): boolean {
    const encoder = new util.TextEncoder();
    let bytes = 0;
    for (const node of this.document) {
      const text = node.id === intent.id ? intent.text : this.drafts.get(node.id)?.text ?? node.text;
      bytes += encoder.encodeInto(node.id + node.parent + node.label + node.action + text).length;
      if (bytes > formTextBudget) { return false; }
    }
    return true;
  }

  private async send(intent: Intent): Promise<void> {
    this.phase = 'busy';
    this.problem = '';
    this.message = '';
    this.publish();
    const serial = nextCounter(this.serial);
    const event: FormEvent = { view: this.view, generation: this.generation, revision: this.revision, serial,
      node: intent.id, action: intent.action, kind: intent.kind, text: intent.text, checked: intent.checked };
    try {
      const reply = await this.call('event', event);
      if (this.disposed) { return; }
      if (!reply) { throw new Error('PluginFormUnavailable'); }
      this.apply(reply, intent, serial);
      if (!reply.failure) { this.sendPending(); }
    } catch (_) { this.interrupt(); }
  }

  private apply(reply: FormReply, intent?: Intent, serial: string = '0'): void {
    if (!/^[a-z0-9-]{1,256}$/.test(reply.view) || !counter(reply.generation) || reply.generation === '0' ||
      !counter(reply.serial) || !counter(reply.revision) || (reply.failure === null) === (reply.nodes === null) ||
      (intent && (reply.view !== this.view || reply.generation !== this.generation))) {
      throw new Error('PluginFormReplyInvalid');
    }
    if (reply.failure) {
      if (reply.revision !== this.revision || (reply.serial !== this.serial && reply.serial !== serial)) {
        throw new Error('PluginFormCountersChanged');
      }
      this.pending.clear();
    } else {
      if (reply.serial !== serial || reply.revision !== nextCounter(this.revision) ||
        !Array.isArray(reply.nodes) || reply.nodes.length === 0 || reply.nodes.length > 128) {
        throw new Error('PluginFormCountersChanged');
      }
      this.document = reply.nodes;
      if (intent && this.drafts.get(intent.id) === intent) { this.drafts.delete(intent.id); }
      this.drafts.forEach((draft: Intent, id: string): void => {
        if (!this.matches(draft)) { this.drafts.delete(id); }
      });
    }
    this.view = reply.view;
    this.generation = reply.generation;
    this.revision = reply.revision;
    this.serial = reply.serial;
    this.problem = reply.failure?.kind ?? '';
    this.message = reply.failure?.message ?? '';
    this.phase = this.document.length > 0 && this.problem !== 'execution' ? 'ready' : 'interrupted';
    this.publish();
  }

  private sendPending(): void {
    for (const intent of this.pending.values()) {
      this.pending.delete(intent.id);
      const node = this.document.find((item: FormNode): boolean => item.id === intent.id);
      if (this.matches(intent) && this.drafts.get(intent.id) === intent) {
        if (intent.text !== node?.text) { this.send(intent); return; }
        this.drafts.delete(intent.id);
      }
    }
  }

  private interrupt(): void {
    if (this.disposed) { return; }
    this.phase = 'interrupted';
    this.pending.clear();
    this.problem = 'connectionLost';
    this.message = '';
    this.publish();
  }

  private publish(): void {
    if (this.disposed) { return; }
    const models = new Map<string, PluginFormNode>();
    const children = new Map<string, PluginFormNode[]>();
    for (const node of this.document) {
      const previous = this.rendered.get(node.id);
      const model = previous?.kind === node.kind ? previous : new PluginFormNode(node.id, node.kind);
      model.update(node, this.drafts.get(node.id)?.text ?? node.text);
      models.set(node.id, model);
      const siblings = children.get(node.parent) ?? [];
      siblings.push(model);
      children.set(node.parent, siblings);
    }
    models.forEach((node: PluginFormNode, id: string): void => {
      const list = children.get(id) ?? [];
      if (node.children.length !== list.length || list.some((child: PluginFormNode, index: number): boolean => child !== node.children[index])) {
        node.children = list;
      }
    });
    this.rendered = models;
    const view = new PluginFormView();
    view.root = children.get('')?.[0];
    view.canEdit = this.phase === 'ready' || this.phase === 'busy';
    view.actionsEnabled = this.phase === 'ready';
    view.busy = this.phase === 'opening' || this.phase === 'busy';
    view.problem = this.problem;
    view.message = this.message;
    this.changed(view);
  }

  private async release(view: string, generation: string): Promise<void> {
    if (!view || generation === '0') { return; }
    try { await this.call('close', { view, generation }); } catch (_) {}
  }

  close(): Promise<void> {
    if (this.closing) { return this.closing; }
    this.disposed = true;
    this.pending.clear();
    // A pending open releases its handle itself, even after the pane disappears.
    this.closing = this.view ? this.release(this.view, this.generation) : this.opening ?? Promise.resolve();
    return this.closing;
  }

  dispose(): void { this.close(); }
}

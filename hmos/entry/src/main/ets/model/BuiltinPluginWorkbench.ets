import { PluginFormNode, PluginFormView, PluginFormWorkbench } from './PluginFormWorkbench';
import { uiText } from './UiStrings';
import { workbench } from './Workbench';

const builtinId: string = 'org.morrow.workbench';

export interface BuiltinPluginState {
  id: string;
  digest: string;
  revision: string;
  enabled: boolean;
  approved: boolean;
  available: boolean;
  writable: boolean;
}

interface BuiltinRequest { id?: string; digest?: string; revision?: string; enabled?: boolean; }
interface BuiltinCommand { action: string; plugin: BuiltinRequest; }
interface BuiltinReply { ok: boolean; plugin?: BuiltinPluginState; }

async function readReply(command: BuiltinCommand, scope?: string, admit?: () => boolean): Promise<BuiltinPluginState> {
  const reply = JSON.parse(await workbench.sendRaw(JSON.stringify(command), scope, admit)) as BuiltinReply;
  const state = reply.plugin;
  if (reply.ok !== true || !state || state.id !== builtinId ||
    typeof state.digest !== 'string' || !/^[0-9a-f]{64}$/.test(state.digest) ||
    typeof state.revision !== 'string' || !/^(0|[1-9][0-9]{0,19})$/.test(state.revision) ||
    BigInt(state.revision) > BigInt('18446744073709551615') ||
    typeof state.available !== 'boolean' || typeof state.approved !== 'boolean' ||
    typeof state.enabled !== 'boolean' || typeof state.writable !== 'boolean' ||
    (state.writable && !(state.available && state.enabled && state.approved))) {
    throw new Error('BuiltinPluginStateUnknown');
  }
  return state;
}

export function readBuiltinState(scope?: string, admit?: () => boolean): Promise<BuiltinPluginState> {
  return readReply({ action: 'builtin_state', plugin: {} }, scope, admit);
}

export class BuiltinPluginView {
  state?: BuiltinPluginState;
  busy: boolean = true;
  message: string = '';
  tool?: PluginFormView;

  status(): string {
    const state = this.state;
    if (!state) { return this.busy ? '正在读取插件状态…' : '插件状态暂时无法读取，请重试。'; }
    if (!state.available) { return '插件管理暂不可用，已有内容仍可读取。'; }
    if (!state.enabled) { return '尚未启用。允许读取和编辑工作台内容后，可继续使用编辑与工具功能。'; }
    if (!state.approved) { return '插件已启用，但内容权限不足；工作台保持只读。可停用后重新确认权限。'; }
    if (!state.writable) { return '插件已允许，但当前工作台只读；处理内容库或插件提示后可刷新状态。'; }
    return '已启用。插件可读取和编辑工作台内容，停用后保留已有资料。';
  }
}

export class BuiltinPluginWorkbench {
  private readonly scope: string;
  private readonly changed: (view: BuiltinPluginView) => void;
  private readonly onWritable: (value: boolean) => void;
  private readonly onConfiguring: (busy: boolean) => void;
  private state?: BuiltinPluginState;
  private form?: PluginFormWorkbench;
  private tool?: PluginFormView;
  private busy: boolean = false;
  private configuring: boolean = false;
  private disposed: boolean = false;
  private message: string = '';

  constructor(scope: string, changed: (view: BuiltinPluginView) => void,
    onWritable: (value: boolean) => void, onConfiguring: (busy: boolean) => void) {
    this.scope = scope;
    this.changed = changed;
    this.onWritable = onWritable;
    this.onConfiguring = onConfiguring;
  }

  private publish(): void {
    if (this.disposed) { return; }
    const view = new BuiltinPluginView();
    view.state = this.state;
    view.busy = this.busy;
    view.message = this.message;
    view.tool = this.tool;
    this.changed(view);
  }

  private async reload(): Promise<void> {
    let current: BuiltinPluginState | undefined;
    try { current = await readBuiltinState(this.scope, (): boolean => !this.disposed); } catch (_) {}
    if (this.disposed) { return; }
    if (!current?.enabled || current.revision !== this.state?.revision || current.digest !== this.state?.digest) {
      await this.closeForm();
    }
    if (this.disposed) { return; }
    this.state = current;
    this.onWritable(current?.writable === true);
  }

  async refresh(): Promise<void> {
    if (this.disposed || this.busy) { return; }
    this.busy = true;
    this.message = '';
    this.publish();
    await this.reload();
    this.busy = false;
    this.publish();
  }

  async configure(): Promise<void> {
    const current = this.state;
    if (this.disposed || this.busy || !current?.available) { return; }
    this.busy = true;
    this.configuring = true;
    this.message = '';
    this.onConfiguring(true);
    this.onWritable(false);
    try {
      await this.closeForm();
      if (this.disposed) { return; }
      const command: BuiltinCommand = { action: 'builtin_configure', plugin: {
        id: builtinId, digest: current.digest, revision: current.revision, enabled: !current.enabled
      } };
      const result = await readReply(command, this.scope, (): boolean => !this.disposed);
      if (this.disposed) { return; }
      if (result.digest !== current.digest || result.enabled === current.enabled ||
        BigInt(result.revision) <= BigInt(current.revision)) {
        throw new Error('BuiltinPluginSettingUnconfirmed');
      }
      this.state = result;
      this.onWritable(result.writable);
    } catch (_) {
      if (this.disposed) { return; }
      // A write may have committed even when its reply was lost. Only read back.
      this.message = '插件设置未确认，请刷新状态后重新选择。';
      await this.reload();
    } finally {
      this.busy = false;
      this.endConfiguration();
      this.publish();
    }
  }

  private endConfiguration(): void {
    if (this.configuring) {
      this.configuring = false;
      this.onConfiguring(false);
    }
  }

  async toggleTool(): Promise<void> {
    const current = this.state;
    if (this.disposed || this.busy || !current?.enabled) { return; }
    if (this.form) {
      this.busy = true;
      await this.closeForm();
      this.busy = false;
      this.publish();
      return;
    }
    this.message = '';
    this.tool = new PluginFormView();
    this.form = new PluginFormWorkbench(builtinId, current.digest, current.revision,
      (view: PluginFormView): void => {
        this.tool = view;
        this.publish();
      }, this.scope);
    this.publish();
    await this.form.open();
  }

  submit(id: string, action: string, kind: string, text: string, checked: boolean): void {
    if (!this.disposed && !this.busy) { this.form?.submit(id, action, kind, text, checked); }
  }

  rejectInput(): void { this.form?.rejectInput(); }

  private async closeForm(): Promise<void> {
    const form = this.form;
    this.form = undefined;
    this.tool = undefined;
    this.publish();
    await form?.close();
  }

  dispose(): void {
    this.disposed = true;
    this.form?.dispose();
    this.form = undefined;
    this.endConfiguration();
  }
}

export interface BuiltinToolLabels { heading: string; input: string; count: string; preview: string; }

function matches(node: PluginFormNode, id: string, kind: string, tone: string = 'normal',
  action: string = '', maxBytes: number = 0): boolean {
  return node.id === id && node.kind === kind && node.tone === tone && node.action === action &&
    node.enabled && !node.checked && node.maxBytes === maxBytes && (id === 'root' || node.children.length === 0);
}

// Flutter's pluginsBuiltinCount ICU uses the count in the last host document.
// The input may already hold a newer local draft while an edit is in flight.
function countLabel(n: number, locale: string): string {
  switch (locale) {
    case 'en': return n + (n === 1 ? ' character' : ' characters') + ' · This session only; not saved as a card';
    case 'ja': return n + ' 文字 · このセッションのみ。カードとしては保存されません';
    case 'ko': return n + '자 · 이 세션에서만 사용하며 카드로 저장되지 않음';
    case 'de': return n + ' Zeichen · Nur diese Sitzung; nicht als Karte gespeichert';
    case 'fr': return n + (n <= 1 ? ' caractère' : ' caractères') + ' · Cette session uniquement ; non enregistré comme carte';
    case 'es': return n + (n === 1 ? ' carácter' : ' caracteres') + ' · Solo esta sesión; no guardado como tarjeta';
    case 'pt': return n + (n <= 1 ? ' caractere' : ' caracteres') + ' · Apenas nesta sessão; não salvo como cartão';
    case 'ru': {
      const teen = n % 100 >= 11 && n % 100 <= 14;
      const noun = !teen && n % 10 === 1 ? ' символ' : !teen && n % 10 >= 2 && n % 10 <= 4 ? ' символа' : ' символов';
      return n + noun + ' · Только в этом сеансе; не сохранено как карточка';
    }
    default: return n + ' 个字符 · 仅本次使用，不保存为卡片';
  }
}

export function builtinToolLabels(root: PluginFormNode, locale: string): BuiltinToolLabels | undefined {
  const nodes = root.children;
  if (nodes.length !== 4 || !matches(root, 'root', 'column') || !matches(nodes[0], 'heading', 'text', 'emphasis') ||
    !matches(nodes[1], 'text', 'textInput', 'normal', 'text.edit', 1024) ||
    !matches(nodes[2], 'count', 'text', 'muted') || !matches(nodes[3], 'preview', 'text') ||
    nodes[0].text !== '文字小工具' || nodes[1].label !== '输入文字') { return undefined; }
  const match = /^(0|[1-9][0-9]{0,3}) 个字符 · 仅本次使用，不保存为卡片$/.exec(nodes[2].text);
  if (!match || Number(match[1]) > 1024) { return undefined; }
  const count = Number(match[1]);
  const preview = nodes[3].text;
  return { heading: uiText(nodes[0].text, locale), input: uiText(nodes[1].label, locale),
    count: countLabel(count, locale),
    preview: count === 0 && preview === '输入后查看大写转换' ? uiText(preview, locale) : preview };
}

import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { CapturedPluginFile, captureBundledPlugin, choosePluginFile, pluginPackageLimit } from './PluginFiles';
import { workbench } from './Workbench';

export interface PluginHandler {
  name: string;
  inputType: string;
  outputType: string;
  maxInputBytes: number;
  maxOutputBytes: number;
}

export interface PluginProvider {
  id: string;
  name: string;
  version: string;
  digest: string;
  enabled: boolean;
}

export interface PluginDependency {
  slot: string;
  handler: string;
  inputType: string;
  outputType: string;
  versionRange: string;
  optional: boolean;
  provider: PluginProvider | null;
}

export interface PluginDependencyPicker {
  id: string;
  digest: string;
  slot: string;
  revision: string;
  candidates: PluginProvider[];
  after: string;
}

export interface PluginWatchCapability {
  handlers: string[];
  maxFrames: number;
  maxWireBytes: number;
  maxWindowMs: number;
  approved: boolean;
}

export interface PluginEntry extends PluginProvider {
  runnable: boolean;
  supportsForm: boolean;
  supportsContentTask?: boolean;
  commandOnly: boolean;
  declared: string[];
  approved: string[];
  ioOnly?: boolean;
  supportsChangesWatch?: boolean;
  maxChangesPageSize?: number | null;
  maxChangesWaitMs?: number | null;
  supportsHttp?: boolean;
  serviceHandlers?: string[];
  supportsServiceRun?: boolean;
  serviceEndpointLimit?: number;
  fileHandlers?: string[];
  directoryHandlers?: string[];
  watch?: PluginWatchCapability | null;
  declaredIo?: string[];
  approvedIo?: string[];
  handlers: PluginHandler[];
  dependencies: PluginDependency[];
}

export interface PluginOutput {
  bytes: number;
  text: string;
  binary: boolean;
  truncated: boolean;
}

interface PluginBody {
  revision: string;
  entries?: PluginEntry[];
  after?: string | null;
  preview?: PluginEntry;
  id?: string;
  digest?: string;
  handler?: string;
  output?: string;
  bytes?: number;
  activeForm?: string | null;
  candidates?: PluginProvider[];
  configurationFailure?: string | null;
}
interface PluginReply { ok: boolean; error: string; plugin?: PluginBody; }
interface PluginArgs {
  revision: string;
  id?: string;
  digest?: string;
  after?: string;
  enabled?: boolean;
  approved?: string[];
  approvedIo?: string[];
  watchApproved?: boolean;
  handler?: string;
  input?: string;
  slot?: string;
  providerId?: string;
  providerDigest?: string;
}
interface PluginCommand { action: string; plugin: PluginArgs; }
interface PendingPackage { file: CapturedPluginFile; entry: PluginEntry; revision: string; }
interface InputFile { name: string; bytes: Uint8Array; }

const maxValueBytes: number = 64 * 1024;

export class PluginView {
  ready: boolean = false;
  busy: boolean = false;
  revision: string = '';
  entries: PluginEntry[] = [];
  hasMore: boolean = false;
  activeForm: string = '';
  dependencyPicker?: PluginDependencyPicker;
  preview?: PluginEntry;
  inputName: string = '';
  inputSize: number = 0;
  output?: PluginOutput;
  error: string = '';
}

export class PluginWorkbench {
  private readonly context: common.UIAbilityContext;
  private readonly changed: (view: PluginView) => void;
  private readonly completeCatalog: boolean;
  private ready: boolean = false;
  private busy: boolean = false;
  private disposed: boolean = false;
  private error: string = '';
  private revision: string = '';
  private entries: PluginEntry[] = [];
  private after: string = '';
  private activeForm: string = '';
  private dependencyPicker: PluginDependencyPicker | undefined;
  private pending: PendingPackage | undefined;
  private input: InputFile | undefined;
  private output: PluginOutput | undefined;

  constructor(context: common.UIAbilityContext, changed: (view: PluginView) => void, completeCatalog: boolean = false) {
    this.context = context;
    this.changed = changed;
    this.completeCatalog = completeCatalog;
  }

  private notify(): void {
    if (this.disposed) { return; }
    const view = new PluginView();
    view.ready = this.ready;
    view.busy = this.busy;
    view.revision = this.revision;
    view.entries = this.entries;
    view.hasMore = this.after.length > 0;
    view.activeForm = this.activeForm;
    view.dependencyPicker = this.dependencyPicker;
    view.preview = this.pending?.entry;
    view.inputName = this.input?.name ?? '';
    view.inputSize = this.input?.bytes.length ?? 0;
    view.output = this.output;
    view.error = this.error;
    this.changed(view);
  }

  private current(): void {
    if (this.disposed) { throw new Error('PluginLibraryClosed'); }
  }

  private async call(action: string, args: PluginArgs, fd?: number): Promise<PluginBody> {
    this.current();
    const command: PluginCommand = { action, plugin: args };
    const wire = JSON.stringify(command);
    const reply = JSON.parse(fd === undefined ? await workbench.sendRaw(wire) : await workbench.importFd(wire, fd)) as PluginReply;
    this.current();
    if (!reply.ok || !reply.plugin || !/^\d{1,20}$/.test(reply.plugin.revision)) {
      throw new Error(reply.error || 'PluginRequestFailed');
    }
    return reply.plugin;
  }

  private async read(after: string = ''): Promise<void> {
    const body = await this.call('plugin_list', { revision: after ? this.revision : '', after });
    if (!Array.isArray(body.entries) || (after && body.revision !== this.revision)) {
      throw new Error('PluginLibraryRevisionChanged');
    }
    this.entries = after ? this.entries.concat(body.entries) : body.entries;
    this.after = body.after ?? '';
    this.activeForm = body.activeForm ?? '';
    if (body.revision !== this.revision) { this.dependencyPicker = undefined; }
    this.revision = body.revision;
    this.ready = true;
  }

  private async refreshCatalog(): Promise<void> {
    await this.read();
    if (this.completeCatalog) {
      this.ready = false;
      for (let page = 1; this.after && page < 86; page++) {
        const previous = this.after;
        await this.read(previous);
        this.ready = false;
        if (this.after && this.after <= previous) { throw new Error('PluginLibraryRevisionChanged'); }
      }
      if (this.after) { throw new Error('PluginLibraryRevisionChanged'); }
      this.ready = true;
    }
  }

  private async run(operation: () => Promise<void>, refreshOnFailure: boolean = false): Promise<void> {
    if (this.disposed || this.busy) { return; }
    this.busy = true;
    this.error = '';
    this.notify();
    try { await operation(); }
    catch (error) {
      this.error = (error as Error).message || 'PluginRequestFailed';
      if (refreshOnFailure && !this.disposed) {
        try { await this.refreshCatalog(); } catch (_) { this.ready = false; }
      }
    } finally {
      this.busy = false;
      if (this.disposed) { await this.releasePending(); }
      this.notify();
    }
  }

  refresh(): Promise<void> {
    return this.run(async (): Promise<void> => {
      this.ready = false;
      await this.refreshCatalog();
    });
  }

  loadMore(): Promise<void> {
    if (!this.after) { return Promise.resolve(); }
    return this.run(() => this.read(this.after), true);
  }

  choosePackage(): Promise<void> {
    return this.run(async (): Promise<void> => {
      if (!this.ready || this.pending) { return; }
      const file = await choosePluginFile(this.context, pluginPackageLimit, true);
      if (!file) { return; }
      try {
        const body = await file.read((fd: number): Promise<PluginBody> => this.call('plugin_inspect', { revision: this.revision }, fd));
        const entry = body.preview;
        if (!entry || !entry.id || !entry.name || !entry.version || !/^[0-9a-f]{64}$/.test(entry.digest) ||
          !Array.isArray(entry.handlers) || (!entry.commandOnly && !entry.ioOnly && entry.handlers.length === 0) || !Array.isArray(entry.dependencies) ||
          !Array.isArray(entry.declared) || !Array.isArray(entry.approved) ||
          body.revision !== this.revision) {
          throw new Error('PluginPreviewInvalid');
        }
        this.pending = { file, entry, revision: body.revision };
      } finally {
        if (!this.pending) { await file.release(); }
      }
    });
  }

  private async releasePending(): Promise<void> {
    const pending = this.pending;
    this.pending = undefined;
    await pending?.file.release();
  }

  cancelPackage(): Promise<void> { return this.run(() => this.releasePending()); }

  install(): Promise<void> {
    return this.run(async (): Promise<void> => {
      const pending = this.pending;
      if (!pending) { return; }
      const args: PluginArgs = { revision: pending.revision, id: pending.entry.id, digest: pending.entry.digest };
      try { await pending.file.read((fd: number): Promise<PluginBody> => this.call('plugin_import', args, fd)); }
      finally { await this.releasePending(); }
      await this.refreshCatalog();
    }, true);
  }

  private async installBundled(name: string, validate: (entry: PluginEntry) => boolean, active: () => boolean): Promise<PluginEntry> {
    const file = await captureBundledPlugin(this.context, name);
    try {
      const inspected = await file.read((fd: number): Promise<PluginBody> =>
        this.call('plugin_inspect', { revision: this.revision }, fd));
      const entry = inspected.preview;
      if (!active() || !entry || !/^[0-9a-f]{64}$/.test(entry.digest) || !validate(entry) || inspected.revision !== this.revision) {
        throw new Error('PluginPreviewInvalid');
      }
      let installed = this.entries.find((value: PluginEntry): boolean => value.id === entry.id);
      if (!installed) {
        await file.read((fd: number): Promise<PluginBody> => this.call('plugin_import', {
          revision: this.revision, id: entry.id, digest: entry.digest
        }, fd));
        await this.refreshCatalog();
        installed = this.entries.find((value: PluginEntry): boolean => value.id === entry.id);
      }
      if (!active() || installed?.digest !== entry.digest) { throw new Error('PluginSelectionChanged'); }
      return installed;
    } finally { await file.release(); }
  }

  enableBundledTransform(name: string, id: string, version: string): Promise<void> {
    return this.run(async (): Promise<void> => {
      if (!this.ready || this.pending) { return; }
      const entry = await this.installBundled(name, (item: PluginEntry): boolean => item.id === id && item.version === version &&
        !item.declared.length && !item.declaredIo?.length && !item.commandOnly && !item.ioOnly && !item.dependencies.length,
        (): boolean => !this.disposed);
      if (!entry.enabled) {
        await this.call('plugin_enable', { revision: this.revision, id, digest: entry.digest, enabled: true, approved: [] });
        await this.refreshCatalog();
      }
    }, true);
  }

  approveBundledHttp(name: string, id: string, digest: string, withCredential: boolean, active: () => boolean): Promise<void> {
    return this.run(async (): Promise<void> => {
      if (!this.ready || this.pending || !active()) { return; }
      const entry = await this.installBundled(name, (item: PluginEntry): boolean => item.id === id && item.digest === digest &&
        item.supportsHttp === true && item.ioOnly === true && !item.declared.length && !item.dependencies.length &&
        item.declaredIo?.slice().sort().join(',') === 'credential-use,http-request', active);
      if (!active()) { return; }
      const approved = entry.approvedIo ?? [];
      const io = Array.from(new Set<string>(approved.concat(withCredential ? ['http-request', 'credential-use'] : ['http-request'])));
      if (io.length !== approved.length) {
        await this.call('plugin_io_approve', { revision: this.revision, id, digest, approvedIo: io });
        await this.refreshCatalog();
      }
      if (active() && !entry.enabled) {
        await this.call('plugin_enable', { revision: this.revision, id, digest, enabled: true, approved: entry.approved });
        await this.refreshCatalog();
      }
    }, true);
  }

  configure(entry: PluginEntry, action: string, enabled: boolean = false, approved?: string[]): Promise<void> {
    return this.run(async (): Promise<void> => {
      this.output = undefined;
      const body = await this.call(action, { revision: this.revision, id: entry.id, digest: entry.digest, enabled, approved });
      await this.refreshCatalog();
      if (body.configurationFailure) { this.error = body.configurationFailure; }
    }, true);
  }

  configureIo(entry: PluginEntry, approvedIo: string[]): Promise<void> {
    return this.run(async (): Promise<void> => {
      await this.call('plugin_io_approve', { revision: this.revision, id: entry.id, digest: entry.digest, approvedIo });
      await this.refreshCatalog();
    }, true);
  }

  configureWatch(entry: PluginEntry, watchApproved: boolean): Promise<void> {
    return this.run(async (): Promise<void> => {
      await this.call('plugin_watch_approve', { revision: this.revision, id: entry.id, digest: entry.digest, watchApproved });
      await this.refreshCatalog();
    }, true);
  }

  private async readCandidates(picker: PluginDependencyPicker): Promise<void> {
    const body = await this.call('plugin_dependency_candidates', {
      revision: picker.revision, id: picker.id, digest: picker.digest, slot: picker.slot, after: picker.after
    });
    if (body.revision !== picker.revision || !Array.isArray(body.candidates)) {
      throw new Error('PluginLibraryRevisionChanged');
    }
    this.dependencyPicker = {
      revision: picker.revision, id: picker.id, digest: picker.digest, slot: picker.slot,
      candidates: picker.candidates.concat(body.candidates), after: body.after ?? ''
    };
  }

  toggleDependency(entry: PluginEntry, slot: string): Promise<void> {
    return this.run(async (): Promise<void> => {
      const previous = this.dependencyPicker;
      this.dependencyPicker = undefined;
      if (previous?.id === entry.id && previous.digest === entry.digest && previous.slot === slot) { return; }
      await this.readCandidates({ id: entry.id, digest: entry.digest, slot,
        revision: this.revision, candidates: [], after: '' });
    }, true);
  }

  moreCandidates(): Promise<void> {
    return this.run(async (): Promise<void> => {
      const picker = this.dependencyPicker;
      if (picker?.after) { await this.readCandidates(picker); }
    }, true);
  }

  updateDependency(entry: PluginEntry, slot: string, revision: string, provider?: PluginProvider): Promise<void> {
    return this.run(async (): Promise<void> => {
      if (revision !== this.revision) { throw new Error('PluginLibraryRevisionChanged'); }
      this.output = undefined;
      await this.call(provider ? 'plugin_dependency_bind' : 'plugin_dependency_unbind', {
        revision, slot, id: entry.id, digest: entry.digest, providerId: provider?.id, providerDigest: provider?.digest
      });
      this.dependencyPicker = undefined;
      await this.read();
    }, true);
  }

  chooseInput(handler: PluginHandler): Promise<void> {
    return this.run(async (): Promise<void> => {
      const file = await choosePluginFile(this.context, Math.min(maxValueBytes, handler.maxInputBytes), false);
      if (!file) { return; }
      try {
        this.current();
        const bytes = await file.bytes();
        this.current();
        this.input = { name: file.name || 'File', bytes };
        this.output = undefined;
      } finally { await file.release(); }
    });
  }

  clearOutput(): void { this.output = undefined; this.notify(); }

  clearInput(): void {
    this.input = undefined;
    this.clearOutput();
  }

  transform(entry: PluginEntry, handler: PluginHandler, text: string): Promise<void> {
    return this.run(async (): Promise<void> => {
      this.output = undefined;
      const bytes = this.input?.bytes ?? new util.TextEncoder().encodeInto(text);
      this.output = formatResult(await this.transformBytes(this.revision, entry, handler, bytes));
    });
  }

  async transformBytes(revision: string, entry: PluginEntry, handler: PluginHandler, bytes: Uint8Array): Promise<Uint8Array> {
    if (revision !== this.revision) { throw new Error('PluginLibraryRevisionChanged'); }
    if (bytes.length > Math.min(maxValueBytes, handler.maxInputBytes)) { throw new Error('PluginTransformInputLimit'); }
    const encoding = new util.Base64Helper();
    const args: PluginArgs = { revision, id: entry.id, digest: entry.digest, handler: handler.name,
      input: bytes.length ? encoding.encodeToStringSync(bytes) : '' };
    const body = await this.call('plugin_transform', args);
    if (body.id !== entry.id || body.digest !== entry.digest || body.handler !== handler.name || body.revision !== revision ||
      typeof body.output !== 'string' || typeof body.bytes !== 'number' || !Number.isSafeInteger(body.bytes) ||
      body.bytes < 0 || body.bytes > Math.min(maxValueBytes, handler.maxOutputBytes)) {
      throw new Error('PluginTransformResultInvalid');
    }
    const output = body.output.length ? encoding.decodeSync(body.output) : new Uint8Array(0);
    if (output.length !== body.bytes) { throw new Error('PluginTransformResultInvalid'); }
    return output;
  }

  dispose(): void {
    this.disposed = true;
    this.input = undefined;
    this.output = undefined;
    if (!this.busy) { this.releasePending(); }
  }
}

export function formatResult(bytes: Uint8Array): PluginOutput {
  try {
    const text = util.TextDecoder.create('utf-8', { fatal: true, ignoreBOM: true }).decodeWithStream(bytes, { stream: false });
    if (/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/.test(text)) { throw new Error('Binary result'); }
    let preview = '';
    let length = 0;
    for (const character of text) {
      if (length === 4096) { return { bytes: bytes.length, text: preview, binary: false, truncated: true }; }
      preview += character;
      length++;
    }
    return { bytes: bytes.length, text: preview, binary: false, truncated: false };
  } catch (_) {
    const preview: string[] = [];
    for (const byte of bytes.subarray(0, 64)) { preview.push(byte.toString(16).padStart(2, '0')); }
    return { bytes: bytes.length, text: preview.join(' '), binary: true, truncated: bytes.length > 64 };
  }
}

import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { image } from '@kit.ImageKit';
import native from 'libmorrow.so';
import { workbench } from './Workbench';

const packageLimit: number = 4276930;
const artworkChunk: number = 32 * 1024;

export interface ThemeTokens {
  background: string; surface: string; ink: string; muted: string;
  accent: string; secondary: string; line: string; radius: number;
}
export interface ThemeEntry { id: string; digest: string; name: string; version: string; overrideMaterials: boolean; }
interface ThemeArtwork { bytes: number; sha256: string; width: number; height: number; }
interface ThemeDescription {
  id: string; schemaVersion: number; name: Record<string, string>; caption: Record<string, string>;
  light: ThemeTokens; dark: ThemeTokens; artwork?: ThemeArtwork;
}
export interface ThemePresentation {
  entry: ThemeEntry; description: ThemeDescription; artwork?: image.PixelMap;
}
interface ThemeIndex { revision: string; entries: ThemeEntry[]; active: string | null; }
interface ThemeBody {
  revision?: string; entries?: ThemeEntry[]; active?: string | null;
  id?: string; digest?: string; name?: string; version?: string;
  description?: ThemeDescription; offset?: number; chunk?: string;
}
interface ThemeReply { ok: boolean; theme?: ThemeBody; }
interface ThemeArgs {
  revision: string; id?: string; digest?: string; offset?: number; override_materials?: boolean;
}
interface ThemeCommand { action: string; theme: ThemeArgs; }
interface CapturedPackage { path: string; directory: string; preview: ThemeEntry; revision: string; }
interface CaptureReply { ok: boolean; byte_length: string; }

export class ThemeView {
  entries: ThemeEntry[] = [];
  active: string | null = null;
  preview?: ThemeEntry;
  presentation?: ThemePresentation;
  ready: boolean = false;
  busy: boolean = false;
  error: string = '';
}

export class ThemeWorkbench {
  private context: common.UIAbilityContext;
  private changed: (view: ThemeView) => void;
  private index: ThemeIndex = { revision: '0', entries: [], active: null };
  private pending: CapturedPackage | undefined;
  private presentation: ThemePresentation | undefined;
  private ready: boolean = false;
  private busy: boolean = false;
  private disposed: boolean = false;
  private error: string = '';

  constructor(context: common.UIAbilityContext, changed: (view: ThemeView) => void) {
    this.context = context;
    this.changed = changed;
  }

  private notify(): void {
    if (this.disposed) { return; }
    const view = new ThemeView();
    view.entries = this.index.entries;
    view.active = this.index.active;
    view.preview = this.pending?.preview;
    view.presentation = this.presentation;
    view.ready = this.ready;
    view.busy = this.busy;
    view.error = this.error;
    this.changed(view);
  }

  private current(): void {
    if (this.disposed) { throw new Error('Theme view closed'); }
  }

  private args(entry?: ThemeEntry): ThemeArgs {
    return { revision: this.index.revision, id: entry?.id, digest: entry?.digest };
  }

  private async call(action: string, args: ThemeArgs, fd?: number): Promise<ThemeBody> {
    this.current();
    const command: ThemeCommand = { action, theme: args };
    const wire = JSON.stringify(command);
    const reply = JSON.parse(fd === undefined ? await workbench.sendRaw(wire) : await workbench.importFd(wire, fd)) as ThemeReply;
    this.current();
    if (reply.ok !== true || !reply.theme) { throw new Error('Theme request failed'); }
    return reply.theme;
  }

  private apply(body: ThemeBody): void {
    if (!body.revision || !/^\d{1,20}$/.test(body.revision) || !Array.isArray(body.entries) ||
      (body.active !== null && typeof body.active !== 'string')) { throw new Error('Theme list unavailable'); }
    this.index = { revision: body.revision, entries: body.entries, active: body.active };
    this.ready = true;
  }

  private async decodeArtwork(entry: ThemeEntry, artwork: ThemeArtwork): Promise<image.PixelMap> {
    if (!Number.isSafeInteger(artwork.bytes) || artwork.bytes < 1 || artwork.bytes > 1024 * 1024 ||
      artwork.width < 1 || artwork.width > 2048 || artwork.height < 1 || artwork.height > 2048) {
      throw new Error('Theme artwork budget');
    }
    const buffer = new ArrayBuffer(artwork.bytes);
    const bytes = new Uint8Array(buffer);
    const base64 = new util.Base64Helper();
    for (let offset = 0; offset < bytes.length; offset += artworkChunk) {
      const args = this.args(entry);
      args.offset = offset;
      const reply = await this.call('theme_artwork', args);
      if (reply.id !== entry.id || reply.digest !== entry.digest || reply.offset !== offset || !reply.chunk) {
        throw new Error('Theme artwork changed');
      }
      const chunk = base64.decodeSync(reply.chunk);
      if (chunk.length !== Math.min(artworkChunk, bytes.length - offset)) { throw new Error('Theme artwork length'); }
      bytes.set(chunk, offset);
    }
    const digest = cryptoFramework.createMd('SHA256');
    await digest.update({ data: bytes });
    const value = await digest.digest();
    let hash = '';
    for (const byte of value.data) { hash += byte.toString(16).padStart(2, '0'); }
    if (hash !== artwork.sha256) { throw new Error('Theme artwork checksum'); }
    this.current();
    const source = image.createImageSource(buffer);
    try {
      const info = await source.getImageInfo();
      if (info.size.width !== artwork.width || info.size.height !== artwork.height) { throw new Error('Theme artwork dimensions'); }
      const pixel = await source.createPixelMap();
      try {
        const size = (await pixel.getImageInfo()).size;
        if (size.width !== artwork.width || size.height !== artwork.height) { throw new Error('Theme artwork dimensions'); }
        this.current();
        return pixel;
      } catch (error) {
        await pixel.release();
        throw error as Error;
      }
    } finally {
      await source.release();
    }
  }

  private async render(entry: ThemeEntry): Promise<ThemePresentation> {
    const reply = await this.call('theme_prepare', this.args(entry));
    const description = reply.description;
    if (reply.id !== entry.id || reply.digest !== entry.digest ||
      !description || description.id !== entry.id || description.schemaVersion !== 1) {
      throw new Error('Theme description changed');
    }
    const artwork = description.artwork ? await this.decodeArtwork(entry, description.artwork) : undefined;
    return { entry, description, artwork };
  }

  private async read(): Promise<void> {
    this.apply(await this.call('theme_list', this.args()));
    const entry = this.index.entries.find((item: ThemeEntry): boolean => item.id === this.index.active);
    const previous = this.presentation;
    if (entry && previous && previous.entry.digest === entry.digest) {
      this.presentation = { entry, description: previous.description, artwork: previous.artwork };
    } else {
      this.presentation = undefined;
      if (entry) { this.presentation = await this.render(entry); }
    }
  }

  private async run(action: () => Promise<void>, writes: boolean = false): Promise<void> {
    if (this.disposed || this.busy) { return; }
    this.busy = true;
    this.error = '';
    this.notify();
    try { await action(); }
    catch (_) {
      this.error = '主题操作未完成，请刷新后核对。';
      if (writes && !this.disposed) {
        try { await this.read(); } catch (_) { this.ready = false; }
      }
    } finally {
      this.busy = false;
      if (this.disposed) { await this.releasePending(); }
      this.notify();
    }
  }

  refresh(): Promise<void> { return this.run(() => this.read()); }

  private async removeCapture(directory: string): Promise<void> {
    try { await fs.unlink(directory + '/data'); } catch (_) {}
    try { await fs.rmdir(directory); } catch (_) {}
  }

  private async releasePending(): Promise<void> {
    const pending = this.pending;
    this.pending = undefined;
    if (pending) { await this.removeCapture(pending.directory); }
  }

  choose(): Promise<void> {
    return this.run(async (): Promise<void> => {
      if (!this.ready || this.pending) { return; }
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.selectMode = picker.DocumentSelectMode.FILE;
      const uris = await new picker.DocumentViewPicker(this.context).select(options);
      this.current();
      if (uris.length === 0) { return; }
      if (uris.length !== 1) { throw new Error('Select a theme package'); }
      const directory = await fs.mkdtemp(this.context.cacheDir + '/morrow-theme-XXXXXX');
      const path = directory + '/data';
      let source: fs.File | undefined;
      let captured: fs.File | undefined;
      try {
        source = await fs.open(uris[0], fs.OpenMode.READ_ONLY);
        const stat = await fs.stat(source.fd);
        if (!stat.isFile() || stat.size < 1 || stat.size > packageLimit) { throw new Error('Theme package size'); }
        captured = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
        const copied = JSON.parse(await native.prepareFile(source.fd, captured.fd, packageLimit)) as CaptureReply;
        if (!copied.ok || copied.byte_length !== stat.size.toString()) { throw new Error('Theme package changed'); }
        const preview = await this.call('theme_inspect', this.args(), captured.fd);
        if (!preview.id || !preview.digest || !preview.version || !preview.name) { throw new Error('Theme preview unavailable'); }
        this.pending = { directory, path, revision: this.index.revision, preview: {
          id: preview.id, digest: preview.digest, name: preview.name, version: preview.version, overrideMaterials: false,
        } };
      } finally {
        try { if (source) { await fs.close(source); } }
        finally {
          try { if (captured) { await fs.close(captured); } }
          finally { if (!this.pending) { await this.removeCapture(directory); } }
        }
      }
    });
  }

  cancel(): Promise<void> { return this.run(() => this.releasePending()); }

  install(): Promise<void> {
    return this.run(async (): Promise<void> => {
      const selected = this.pending;
      if (!selected) { return; }
      const file = await fs.open(selected.path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
      try {
        const args = this.args(selected.preview);
        args.revision = selected.revision;
        this.apply(await this.call('theme_import', args, file.fd));
        if (this.index.active !== this.presentation?.entry.id) { this.presentation = undefined; }
      } finally {
        try { await fs.close(file); }
        finally { await this.releasePending(); }
      }
    }, true);
  }

  activate(entry: ThemeEntry): Promise<void> {
    return this.run(async (): Promise<void> => {
      const presentation = await this.render(entry);
      try { this.apply(await this.call('theme_activate', this.args(entry))); }
      catch (error) { await presentation.artwork?.release(); throw error as Error; }
      this.presentation = presentation;
    }, true);
  }

  change(action: string, entry: ThemeEntry, overrideMaterials: boolean = false): Promise<void> {
    return this.run(async (): Promise<void> => {
      const args = this.args(entry);
      args.override_materials = overrideMaterials;
      this.apply(await this.call(action, args));
      const active = this.index.entries.find((item: ThemeEntry): boolean => item.id === this.index.active);
      if (active && this.presentation && this.presentation.entry.digest === active.digest) {
        this.presentation = { entry: active, description: this.presentation.description, artwork: this.presentation.artwork };
      } else if (!active) { this.presentation = undefined; }
    }, true);
  }

  dispose(): void {
    this.disposed = true;
    this.presentation = undefined;
    if (!this.busy) { this.releasePending(); }
  }
}

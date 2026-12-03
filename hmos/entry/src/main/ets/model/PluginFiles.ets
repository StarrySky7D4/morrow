import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import native from 'libmorrow.so';

export const pluginPackageLimit: number = 4276930;
interface CaptureReply { ok: boolean; byte_length: string; }

export class CapturedPluginFile {
  readonly name: string;
  readonly length: number;
  private directory: string;
  private path: string;

  constructor(directory: string, name: string, length: number) {
    this.directory = directory;
    this.path = directory + '/data';
    this.name = name;
    this.length = length;
  }

  async read<T>(receive: (fd: number) => Promise<T>): Promise<T> {
    const file = await fs.open(this.path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
    try {
      const stat = await fs.stat(file.fd);
      if (!stat.isFile() || stat.size !== this.length) { throw new Error('Plugin input changed'); }
      return await receive(file.fd);
    } finally { await fs.close(file); }
  }

  bytes(): Promise<Uint8Array> {
    return this.read(async (fd: number): Promise<Uint8Array> => {
      const result = new Uint8Array(this.length);
      const chunk = new ArrayBuffer(Math.min(this.length, 16384));
      for (let offset = 0; offset < result.length;) {
        const count = await fs.read(fd, chunk, { offset, length: Math.min(chunk.byteLength, result.length - offset) });
        if (count <= 0 || offset + count > result.length) { throw new Error('Plugin input changed'); }
        result.set(new Uint8Array(chunk, 0, count), offset);
        offset += count;
      }
      return result;
    });
  }

  async release(): Promise<void> {
    try { await fs.unlink(this.path); } catch (_) {}
    try { await fs.rmdir(this.directory); } catch (_) {}
  }
}

export async function captureBundledPlugin(context: common.UIAbilityContext, name: string): Promise<CapturedPluginFile> {
  const bytes = await context.resourceManager.getRawFileContent(name);
  if (bytes.length === 0 || bytes.length > pluginPackageLimit) { throw new Error('PluginPreviewInvalid'); }
  const directory = await fs.mkdtemp(context.cacheDir + '/morrow-plugin-XXXXXX');
  const captured = new CapturedPluginFile(directory, name, bytes.length);
  try {
    const file = await fs.open(directory + '/data', fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
    try {
      for (let offset = 0; offset < bytes.length;) {
        const written = await fs.write(file.fd, bytes.buffer.slice(bytes.byteOffset + offset, bytes.byteOffset + bytes.length));
        if (written <= 0 || written > bytes.length - offset) { throw new Error('PluginPreviewInvalid'); }
        offset += written;
      }
    } finally { await fs.close(file); }
    return captured;
  } catch (error) {
    await captured.release();
    throw error as Error;
  }
}

async function selectPluginUri(context: common.UIAbilityContext, packages: boolean): Promise<string | undefined> {
  const options = new picker.DocumentSelectOptions();
  options.maxSelectNumber = 1;
  options.selectMode = picker.DocumentSelectMode.FILE;
  if (packages) { options.fileSuffixFilters = ['Morrow|.morrowplugin,.mplugin,.MORROWPLUGIN,.MPLUGIN']; }
  const uris = await new picker.DocumentViewPicker(context).select(options);
  if (uris.length === 0) { return undefined; }
  if (uris.length !== 1) { throw new Error('Select one plugin file'); }
  return uris[0];
}

export class SelectedPluginFile {
  readonly name: string;
  private source: fs.File;

  constructor(source: fs.File, name: string) {
    this.source = source;
    this.name = name;
  }

  get fd(): number { return this.source.fd; }

  async close(): Promise<void> { await fs.close(this.source); }
}

export async function choosePluginFileHandle(context: common.UIAbilityContext): Promise<SelectedPluginFile | undefined> {
  const uri = await selectPluginUri(context, false);
  if (!uri) { return undefined; }
  const source = await fs.open(uri, fs.OpenMode.READ_ONLY);
  return new SelectedPluginFile(source, displayName(uri.slice(uri.lastIndexOf('/') + 1)));
}

export async function choosePluginFolderHandle(context: common.UIAbilityContext): Promise<SelectedPluginFile | undefined> {
  if (!canIUse('SystemCapability.FileManagement.UserFileService.FolderSelection')) {
    throw new Error('Folder selection unavailable');
  }
  const options = new picker.DocumentSelectOptions();
  options.maxSelectNumber = 1;
  options.selectMode = picker.DocumentSelectMode.FOLDER;
  const uris = await new picker.DocumentViewPicker(context).select(options);
  if (uris.length === 0) { return undefined; }
  if (uris.length !== 1) { throw new Error('Select one plugin folder'); }
  const uri = uris[0];
  const folder = await fs.open(uri, fs.OpenMode.READ_ONLY);
  return new SelectedPluginFile(folder, displayName(uri.replace(/\/$/, '').split('/').pop() ?? ''));
}

export async function choosePluginFile(context: common.UIAbilityContext, limit: number, packages: boolean): Promise<CapturedPluginFile | undefined> {
  const uri = await selectPluginUri(context, packages);
  if (!uri) { return undefined; }
  const source = await fs.open(uri, fs.OpenMode.READ_ONLY);
  let captured: CapturedPluginFile | undefined;
  try {
    const stat = await fs.stat(source.fd);
    if (!stat.isFile() || stat.size < 0 || stat.size > limit || (packages && stat.size === 0)) {
      throw new Error('Plugin file size');
    }
    const directory = await fs.mkdtemp(context.cacheDir + '/morrow-plugin-XXXXXX');
    const encoded = uri.slice(uri.lastIndexOf('/') + 1);
    captured = new CapturedPluginFile(directory, displayName(encoded), stat.size);
    try {
      const file = await fs.open(directory + '/data', fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
      try {
        if (stat.size > 0) {
          const reply = JSON.parse(await native.prepareFile(source.fd, file.fd, limit)) as CaptureReply;
          if (!reply.ok || reply.byte_length !== stat.size.toString()) { throw new Error('Plugin input changed'); }
        }
      } finally { await fs.close(file); }
      return captured;
    } catch (error) {
      await captured.release();
      throw error as Error;
    }
  } finally {
    try { await fs.close(source); }
    catch (error) {
      await captured?.release();
      throw error as Error;
    }
  }
}

function displayName(encoded: string): string {
  try { return decodeURIComponent(encoded).slice(0, 256); }
  catch (_) { return encoded.slice(0, 256); }
}

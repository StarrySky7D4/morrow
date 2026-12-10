import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { text } from '@kit.ArkGraphics2D';
import { util } from '@kit.ArkTS';
import native from 'libmorrow.so';
import { workbench } from './Workbench';
import { FontChoice, FontReply, FontWorkbench, checkedFontChoice, resolvedFontFamily, validFontAsset, validFontFamily } from './FontWorkbench';

const FILE_LIMIT: number = 20 * 1024 * 1024;
const REGISTRATION_LIMIT: number = 8;
const REGISTRATION_BYTES: number = 64 * 1024 * 1024;

export async function readSystemFontFamilies(): Promise<string[]> {
  const descriptors = await text.matchFontDescriptors({});
  const names = new Set<string>();
  for (const descriptor of descriptors) {
    const family = descriptor.fontFamily?.trim();
    if (family && validFontFamily(family) && family !== 'HarmonyOS Sans') { names.add(family); }
  }
  return ['HarmonyOS Sans', ...Array.from(names).sort((a: string, b: string): number => a.localeCompare(b))];
}

interface CheckedBytes {
  byteLength: number;
  sha256: string;
}

interface FileReply {
  ok: boolean;
  error: string;
  byte_length: string;
  sha256: string;
}

function readBytes(raw: string): CheckedBytes {
  const reply = JSON.parse(raw) as FileReply;
  if (!reply || reply.ok !== true || reply.error !== '' || !validFontAsset(reply.sha256) ||
    typeof reply.byte_length !== 'string' || !/^[1-9][0-9]*$/.test(reply.byte_length)) {
    throw new Error('Font bytes could not be verified');
  }
  const byteLength = Number(reply.byte_length);
  if (!Number.isSafeInteger(byteLength) || byteLength < 12 || byteLength > FILE_LIMIT) {
    throw new Error('Invalid font file size');
  }
  return { byteLength, sha256: reply.sha256 };
}

async function statIfPresent(path: string): Promise<fs.Stat | undefined> {
  try {
    return await fs.lstat(path);
  } catch (error) {
    if ((error as BusinessError).code === 13900002) { return undefined; }
    throw error as Error;
  }
}

async function syncDirectory(path: string): Promise<void> {
  const directory = await fs.open(path, fs.OpenMode.READ_ONLY | fs.OpenMode.DIR | fs.OpenMode.NOFOLLOW);
  try {
    await fs.fsync(directory.fd);
  } finally {
    await fs.close(directory);
  }
}

export class FontFiles {
  readonly settings: FontWorkbench;
  private filesDir: string;
  private root: string;
  private static registrations: Map<string, Promise<void>> = new Map<string, Promise<void>>();
  private static registeredBytes: number = 0;
  private static registrationTail: Promise<void> = Promise.resolve();

  constructor(filesDir: string) {
    this.filesDir = filesDir;
    this.root = filesDir + '/hmos-font-assets';
    this.settings = new FontWorkbench({
      send: async (request: string): Promise<FontReply> => JSON.parse(await workbench.sendRaw(request)) as FontReply,
      loadAsset: (asset: string): Promise<void> => this.loadAsset(asset),
      operation: (): string => util.generateRandomUUID(true)
    });
  }

  async pick(context: common.UIAbilityContext, waitForForeground: () => Promise<boolean>,
    owns: () => boolean): Promise<FontChoice | undefined> {
    if (context.filesDir !== this.filesDir || !owns()) { return undefined; }
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FILE;
    options.fileSuffixFilters = ['TrueType / OpenType|.ttf,.otf'];
    const files = await new picker.DocumentViewPicker(context).select(options);
    if (!Array.isArray(files) || files.length > 1) {
      throw new Error('Unexpected font selection');
    }
    if (!files.length) { return undefined; }
    const uri = files[0];
    if (typeof uri !== 'string' || !uri || uri.length > 16384 || /[\u0000-\u001f\u007f]/.test(uri)) {
      throw new Error('Unexpected font document URI');
    }
    if (!await waitForForeground() || !owns()) { return undefined; }
    return this.capture(uri, owns);
  }

  private async directory(create: boolean): Promise<void> {
    let stat = await statIfPresent(this.root);
    if (!stat && create) {
      await fs.mkdir(this.root);
      await syncDirectory(this.filesDir);
      stat = await fs.lstat(this.root);
    }
    if (!stat || !stat.isDirectory() || stat.isSymbolicLink()) {
      throw new Error('Private font directory unavailable');
    }
  }

  private async inspect(path: string): Promise<CheckedBytes> {
    const stat = await fs.lstat(path);
    if (!stat.isFile() || stat.isSymbolicLink()) { throw new Error('Private font file unavailable'); }
    const file = await fs.open(path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
    try {
      const data = readBytes(await native.inspectFont(file.fd));
      if (data.byteLength !== stat.size) { throw new Error('Font file size changed'); }
      return data;
    } finally {
      await fs.close(file);
    }
  }

  private async capture(uri: string, owns: () => boolean): Promise<FontChoice | undefined> {
    await this.directory(true);
    if (!owns()) { return undefined; }
    const stage = await fs.mkdtemp(this.root + '/incoming-XXXXXX');
    if (!stage.startsWith(this.root + '/') || !/^incoming-[A-Za-z0-9]{6}$/.test(stage.slice(this.root.length + 1))) {
      throw new Error('Private font staging directory unavailable');
    }
    const file = stage + '/font.sfnt';
    let handlesClosed = true;
    try {
      let source: fs.File | undefined;
      let target: fs.File | undefined;
      let data: CheckedBytes;
      const choice = new FontChoice();
      try {
        if (!owns()) { return undefined; }
        source = await fs.open(uri, fs.OpenMode.READ_ONLY);
        const original = await fs.stat(source.fd);
        if (!original.isFile() || original.size > FILE_LIMIT) { throw new Error('Invalid selected font size'); }
        choice.name = source.name.split(/[\\/]/).pop() || '';
        if (!owns()) { return undefined; }
        target = await fs.open(file, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.NOFOLLOW);
        data = readBytes(await native.prepareFile(source.fd, target.fd, FILE_LIMIT));
      } finally {
        try {
          try {
            if (target) { await fs.close(target); }
          } finally {
            if (source) { await fs.close(source); }
          }
        } catch (error) {
          handlesClosed = false;
          throw error as Error;
        }
      }
      if (!owns()) { return undefined; }
      const verified = await this.inspect(file);
      if (verified.sha256 !== data.sha256 || verified.byteLength !== data.byteLength) {
        throw new Error('Font capture changed');
      }
      choice.asset = verified.sha256;
      const selected = checkedFontChoice(choice);
      const originalPath = this.root + '/' + selected.asset + '.sfnt';
      const exists = await statIfPresent(originalPath);
      if (!owns()) { return undefined; }
      if (!exists) {
        // The single application settings owner admits only one capture at a
        // time. The archive is private and each name is a verified digest.
        await fs.rename(file, originalPath);
      }
      const published = await this.inspect(originalPath);
      if (published.sha256 !== selected.asset || published.byteLength !== verified.byteLength) {
        throw new Error('Existing private font could not be verified');
      }
      await syncDirectory(this.root);
      return owns() ? selected : undefined;
    } finally {
      if (handlesClosed) {
        const entries = await fs.listFile(stage);
        if (entries.length === 1 && entries[0] === 'font.sfnt') {
          const stat = await fs.lstat(file);
          if (!stat.isFile() || stat.isSymbolicLink()) { throw new Error('Unexpected staged font file'); }
          await fs.unlink(file);
        } else if (entries.length !== 0) {
          throw new Error('Unexpected private font staging contents');
        }
        await fs.rmdir(stage);
      }
    }
  }

  private async loadAsset(asset: string): Promise<void> {
    if (!validFontAsset(asset)) { throw new Error('Invalid font asset'); }
    await this.directory(false);
    const path = this.root + '/' + asset + '.sfnt';
    const data = await this.inspect(path);
    if (data.sha256 !== asset) { throw new Error('Private font digest mismatch'); }
    const loaded = FontFiles.registrations.get(asset);
    if (loaded) { return loaded; }
    if (FontFiles.registrations.size >= REGISTRATION_LIMIT || FontFiles.registeredBytes + data.byteLength > REGISTRATION_BYTES) {
      throw new Error('Font session registration limit');
    }
    const choice = new FontChoice();
    choice.asset = asset;
    // A failed or in-flight load is charged too. The renderer may be holding
    // its bytes, so only a new app process resets this budget.
    FontFiles.registeredBytes += data.byteLength;
    const registration = FontFiles.registrationTail.then((): Promise<void> =>
      text.FontCollection.getGlobalInstance().loadFontWithCheck(resolvedFontFamily(choice), 'file://' + path, 0));
    FontFiles.registrations.set(asset, registration);
    FontFiles.registrationTail = registration.then((): void => {}, (): void => {});
    return registration;
  }
}

const appFonts: Map<string, FontFiles> = new Map<string, FontFiles>();

export function applicationFontFiles(context: common.UIAbilityContext): FontFiles {
  const current = appFonts.get(context.filesDir);
  if (current) { return current; }
  const files = new FontFiles(context.filesDir);
  appFonts.set(context.filesDir, files);
  return files;
}

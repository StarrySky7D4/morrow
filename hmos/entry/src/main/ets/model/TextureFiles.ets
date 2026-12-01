import { common } from '@kit.AbilityKit';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { image } from '@kit.ImageKit';
import { media } from '@kit.MediaKit';
import native from 'libmorrow.so';
import { TextureSource, checkedTextureSource, isTrackCoverName, textureAssetName, textureKind, textureLimit } from './TextureSource';

interface CaptureReply {
  ok: boolean;
  error: string;
  byte_length: string;
  sha256: string;
}

async function statIfPresent(path: string): Promise<fs.Stat | undefined> {
  try { return await fs.lstat(path); }
  catch (error) {
    if ((error as BusinessError).code === 13900002) { return undefined; }
    throw error as Error;
  }
}

async function syncDirectory(path: string): Promise<void> {
  const directory = await fs.open(path, fs.OpenMode.READ_ONLY | fs.OpenMode.DIR | fs.OpenMode.NOFOLLOW);
  try { await fs.fsync(directory.fd); }
  finally { await fs.close(directory); }
}

export class TextureFiles {
  private filesDir: string;
  private root: string;

  constructor(filesDir: string) {
    this.filesDir = filesDir;
    this.root = filesDir + '/hmos-texture-assets';
  }

  async pick(context: common.UIAbilityContext, waitForForeground: () => Promise<boolean>,
    owns: () => boolean, trackCover: boolean = false): Promise<TextureSource | undefined> {
    if (context.filesDir !== this.filesDir || !owns()) { return undefined; }
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FILE;
    options.fileSuffixFilters = trackCover ? ['图片|.png,.jpg,.jpeg,.webp'] :
      ['图片 / GIF / 视频|.png,.jpg,.jpeg,.webp,.gif,.bmp,.mp4,.webm,.mov,.mkv,.m4v'];
    const selected = await new picker.DocumentViewPicker(context).select(options);
    if (!Array.isArray(selected) || selected.length > 1) { throw new Error('Invalid texture selection'); }
    if (!selected.length) { return undefined; }
    const uri = selected[0];
    if (typeof uri !== 'string' || !uri || uri.length > 16384 || /[\u0000-\u001f\u007f]/.test(uri)) {
      throw new Error('Invalid texture document URI');
    }
    if (!await waitForForeground() || !owns()) { return undefined; }
    return this.capture(uri, owns, trackCover);
  }

  async resolve(source: TextureSource, owns: () => boolean): Promise<string> {
    const path = this.root + '/' + textureAssetName(source);
    await this.directory(false);
    await this.verify(path, source, owns);
    if (!owns()) { throw new Error('Texture source changed'); }
    return fileUri.getUriFromPath(path);
  }

  private async directory(create: boolean): Promise<void> {
    let stat = await statIfPresent(this.root);
    if (!stat && create) {
      try { await fs.mkdir(this.root); }
      catch (error) { if (!(await statIfPresent(this.root))) { throw error as Error; } }
      await syncDirectory(this.filesDir);
      stat = await fs.lstat(this.root);
    }
    if (!stat || !stat.isDirectory() || stat.isSymbolicLink()) { throw new Error('Texture directory unavailable'); }
  }

  private async capture(uri: string, owns: () => boolean, trackCover: boolean): Promise<TextureSource | undefined> {
    await this.directory(true);
    if (!owns()) { return undefined; }
    const stage = await fs.mkdtemp(this.root + '/incoming-XXXXXX');
    if (!stage.startsWith(this.root + '/') || !/^incoming-[A-Za-z0-9]{6}$/.test(stage.slice(this.root.length + 1))) {
      throw new Error('Texture staging directory unavailable');
    }
    const stagedPath = stage + '/media';
    let handlesClosed = true;
    try {
      let input: fs.File | undefined;
      let output: fs.File | undefined;
      let selected: TextureSource;
      try {
        if (!owns()) { return undefined; }
        input = await fs.open(uri, fs.OpenMode.READ_ONLY);
        const name = input.name.split(/[\\/]/).pop() || '';
        const kind = textureKind(name);
        if (trackCover && !isTrackCoverName(name)) { throw new Error('请选择 PNG、JPEG 或 WebP 封面。'); }
        if (!kind) { throw new Error('Unsupported texture format'); }
        const limit = textureLimit(kind);
        const stat = await fs.stat(input.fd);
        if (!stat.isFile() || stat.size <= 0 || stat.size > limit) { throw new Error('Invalid texture file size'); }
        if (!owns()) { return undefined; }
        output = await fs.open(stagedPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.NOFOLLOW);
        // The existing Rust media copy streams and fsyncs the original bytes.
        const copied = JSON.parse(await native.prepareMusicFile(input.fd, output.fd, limit)) as CaptureReply;
        if (!copied || copied.ok !== true || copied.error !== '' || copied.byte_length !== stat.size.toString()) {
          throw new Error('Texture bytes could not be captured');
        }
        selected = checkedTextureSource({ name, kind, asset: copied.sha256, byteLength: stat.size });
      } finally {
        try {
          try { if (output) { await fs.close(output); } }
          finally { if (input) { await fs.close(input); } }
        } catch (error) {
          handlesClosed = false;
          throw error as Error;
        }
      }
      if (!owns()) { return undefined; }
      await this.verify(stagedPath, selected, owns);
      await this.probe(stagedPath, selected);
      if (!owns()) { return undefined; }
      const target = this.root + '/' + textureAssetName(selected);
      if (await statIfPresent(target)) { await this.verify(target, selected, owns); }
      else { await fs.rename(stagedPath, target); }
      await syncDirectory(this.root);
      return owns() ? selected : undefined;
    } finally {
      if (handlesClosed) {
        const staged = await statIfPresent(stagedPath);
        if (staged) {
          if (!staged.isFile() || staged.isSymbolicLink()) { throw new Error('Unexpected staged texture'); }
          await fs.unlink(stagedPath);
        }
        await fs.rmdir(stage);
      }
    }
  }

  private async verify(path: string, source: TextureSource, owns: () => boolean): Promise<void> {
    const info = await fs.lstat(path);
    if (!info.isFile() || info.isSymbolicLink() || info.size !== source.byteLength || !owns()) {
      throw new Error('Texture original unavailable');
    }
    const file = await fs.open(path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
    try {
      const digest = cryptoFramework.createMd('SHA256');
      const buffer = new ArrayBuffer(512 * 1024);
      let offset = 0;
      while (offset < source.byteLength) {
        if (!owns()) { throw new Error('Texture source changed'); }
        const length = Math.min(buffer.byteLength, source.byteLength - offset);
        const count = await fs.read(file.fd, buffer, { offset, length });
        if (!Number.isSafeInteger(count) || count <= 0 || count > length) { throw new Error('Texture original truncated'); }
        await digest.update({ data: new Uint8Array(buffer, 0, count) });
        offset += count;
      }
      const hash = await digest.digest();
      const text: string[] = [];
      for (const byte of hash.data) { text.push(byte.toString(16).padStart(2, '0')); }
      const final = await fs.stat(file.fd);
      if (!final.isFile() || final.size !== source.byteLength || text.join('') !== source.asset) {
        throw new Error('Texture original digest mismatch');
      }
    } finally { await fs.close(file); }
  }

  private async probe(path: string, source: TextureSource): Promise<void> {
    const file = await fs.open(path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
    try {
      if (source.kind === 'video') {
        const extractor = await media.createAVMetadataExtractor();
        try {
          extractor.fdSrc = { fd: file.fd, offset: 0, length: source.byteLength };
          const metadata = await extractor.fetchMetadata();
          if (!(Number(metadata.videoWidth) > 0 && Number(metadata.videoHeight) > 0 && Number(metadata.duration) > 0)) {
            throw new Error('Texture video has no playable picture');
          }
        } finally { await extractor.release(); }
      } else {
        const decoder = image.createImageSource(file.fd);
        try {
          const info = await decoder.getImageInfo();
          const mime = info.mimeType.toLowerCase();
          const accepted = ['image/png', 'image/jpeg', 'image/webp', 'image/bmp', 'image/x-ms-bmp', 'image/gif'];
          const size = info.size;
          if (!accepted.includes(mime) || (source.kind === 'gif') !== (mime === 'image/gif') ||
            size.width <= 0 || size.height <= 0 || size.width * size.height > 64 * 1024 * 1024) {
            throw new Error('Invalid texture image');
          }
          const scale = Math.min(1, 128 / Math.max(size.width, size.height));
          const frame = await decoder.createPixelMap({ desiredSize: {
            width: Math.max(1, Math.round(size.width * scale)), height: Math.max(1, Math.round(size.height * scale))
          } });
          await frame.release();
        } finally { await decoder.release(); }
      }
    } finally { await fs.close(file); }
  }
}

import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { http } from '@kit.NetworkKit';

// Keep compressed network bytes in a sandbox file for the image decoder.
const networkGifLimit: number = 100 * 1024 * 1024;
const maxDecodedPixels: number = 8 * 1024 * 1024;

export class TextureGifDownload {
  private directory: string = '';
  private closed: boolean = false;
  private cancelTransfer: (() => void) | undefined;
  private pending: Promise<string> | undefined;

  open(address: string, cacheDir: string): Promise<string> {
    if (this.closed || this.pending) { return Promise.reject(new Error('GIF download unavailable')); }
    this.pending = this.download(address, cacheDir);
    return this.pending;
  }

  private async download(address: string, cacheDir: string): Promise<string> {
    this.directory = await fs.mkdtemp(cacheDir + '/texture-gif-XXXXXX');
    if (this.closed) { throw new Error('GIF download closed'); }
    const path = this.directory + '/canvas.gif';
    const file = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.NOFOLLOW);
    try {
      if (this.closed) { throw new Error('GIF download closed'); }
      await this.receive(address, file.fd);
    } finally {
      await fs.close(file);
    }
    return fileUri.getUriFromPath(path);
  }

  private receive(address: string, fd: number): Promise<void> {
    const request = http.createHttp();
    return new Promise<void>((resolve, reject): void => {
      let offset = 0;
      let ended = false;
      let confirmed = false;
      let done = false;
      const timer = setTimeout((): void => finish(new Error('GIF download timed out')), 60000);
      const finish = (error?: Error): void => {
        if (done) { return; }
        done = true;
        clearTimeout(timer);
        this.cancelTransfer = undefined;
        try { request.destroy(); } catch (_) { /* A late event cannot write after done. */ }
        if (error) { reject(error); } else { resolve(); }
      };
      const check = (): void => {
        if (ended && confirmed) { finish(offset > 0 ? undefined : new Error('GIF response empty')); }
      };
      this.cancelTransfer = (): void => finish(new Error('GIF download closed'));
      try {
        request.on('dataReceive', (chunk: ArrayBuffer): void => {
          if (done || chunk.byteLength === 0) { return; }
          try {
            if (chunk.byteLength > networkGifLimit - offset ||
              fs.writeSync(fd, chunk, { offset, length: chunk.byteLength }) !== chunk.byteLength) {
              throw new Error('GIF response could not be saved');
            }
            offset += chunk.byteLength;
          } catch (error) { finish(error as Error); }
        });
        request.on('dataEnd', (): void => { ended = true; check(); });
        request.requestInStream(address, {
          method: http.RequestMethod.GET, usingCache: false, maxLimit: networkGifLimit,
          connectTimeout: 15000, readTimeout: 60000
        }).then((status: number): void => {
          if (status !== http.ResponseCode.OK) { finish(new Error('GIF request failed')); return; }
          confirmed = true;
          check();
        }, (error: BusinessError): void => finish(error));
      } catch (error) { finish(error as Error); }
    });
  }

  async dispose(): Promise<void> {
    if (this.closed) { return; }
    this.closed = true;
    this.cancelTransfer?.();
    try { await this.pending; } catch (_) { /* The staging file can still exist. */ }
    if (!this.directory) { return; }
    try { await fs.unlink(this.directory + '/canvas.gif'); }
    catch (error) { if ((error as BusinessError).code !== 13900002) { throw error as Error; } }
    await fs.rmdir(this.directory);
  }
}

export class TextureGifFrames {
  private file: fs.File | undefined;
  private source: image.ImageSource | undefined;
  private target: image.Size = { width: 1, height: 1 };
  frameCount: number = 0;
  delays: number[] = [];
  iterations: number = 1;

  async open(uri: string, viewport: image.Size): Promise<void> {
    const file = await fs.open(uri, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
    this.file = file;
    const source = image.createImageSource(file.fd);
    this.source = source;
    const info = await source.getImageInfo();
    const width = info.size.width;
    const height = info.size.height;
    if (info.mimeType.toLowerCase() !== 'image/gif' || width <= 0 || height <= 0) {
      throw new Error('Canvas animation is not a GIF');
    }
    const scale = Math.min(1, Math.max(viewport.width / width, viewport.height / height),
      Math.sqrt(maxDecodedPixels / (width * height)));
    this.target = { width: Math.max(1, Math.round(width * scale)), height: Math.max(1, Math.round(height * scale)) };
    this.frameCount = await source.getFrameCount();
    if (!Number.isSafeInteger(this.frameCount) || this.frameCount <= 0) { throw new Error('GIF has no frames'); }
    if (this.frameCount > 1) {
      this.delays = await source.getDelayTimeList();
      const loops = await source.getImageProperty(image.PropertyKey.GIF_LOOP_COUNT).catch((): string => '');
      const count = Number(loops);
      this.iterations = loops === '0' ? -1 : Number.isSafeInteger(count) && count > 0 ? count : 1;
    }
  }

  frame(index: number): Promise<image.PixelMap> {
    if (!this.source) { return Promise.reject(new Error('GIF source unavailable')); }
    return this.source.createPixelMap({ index, desiredSize: this.target });
  }

  async close(): Promise<void> {
    try { await this.source?.release(); }
    finally { if (this.file) { await fs.close(this.file); } }
  }
}

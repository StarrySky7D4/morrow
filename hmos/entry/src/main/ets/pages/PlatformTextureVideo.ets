import { media } from '@kit.MediaKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ResolvedTexture } from '../model/TextureSource';
import { TextureVideoEvents, TextureVideoPlayer } from '../model/TextureVideo';

class TextureVideoReply {
  expected: string;
  finish: (received: boolean) => void;

  constructor(expected: string, finish: (received: boolean) => void) {
    this.expected = expected;
    this.finish = finish;
  }
}

export class PlatformTextureVideo implements TextureVideoPlayer {
  private source: ResolvedTexture;
  private surface: string;
  private events: TextureVideoEvents;
  private file: fs.File | undefined;
  private player: media.AVPlayer | undefined;
  private reply: TextureVideoReply | undefined;
  private audio: boolean = false;
  private closing: boolean = false;
  private openCancelled: boolean = false;

  constructor(source: ResolvedTexture, surface: string, events: TextureVideoEvents) {
    this.source = source;
    this.surface = surface;
    this.events = events;
  }

  async open(): Promise<void> {
    let file: fs.File | undefined;
    if (!this.source.online) {
      file = await fs.open(this.source.uri, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
      this.file = file;
      const info = await fs.stat(file.fd);
      if (!info.isFile() || info.size !== this.source.byteLength) { throw new Error('Canvas video file changed'); }
    }

    const player = await media.createAVPlayer();
    this.player = player;
    if (this.openCancelled) { throw new Error('Canvas video source changed'); }
    player.on('stateChange', (state: media.AVPlayerState): void => {
      if (this.closing) { return; }
      this.acknowledge(state);
      this.events.changed();
    });
    player.on('startRenderFrame', (): void => {
      if (!this.closing) { this.events.frame(); }
    });
    player.on('videoSizeChange', (width: number, height: number): void => {
      if (!this.closing) { this.events.size(width, height); }
    });
    player.on('volumeChange', (volume: number): void => this.acknowledge('volume:' + volume));
    player.on('error', (_error: BusinessError): void => {
      if (this.closing) { return; }
      this.reply?.finish(false);
      this.events.failed();
    });
    await this.waitFor('initialized', (): void => {
      if (file) { player.fdSrc = { fd: file.fd, offset: 0, length: this.source.byteLength }; }
      else { player.url = this.source.uri; }
    }, this.source.online ? 15000 : 6000);
    if (this.openCancelled) { throw new Error('Canvas video source changed'); }
    player.surfaceId = this.surface;
    if (this.source.online) {
      await this.waitFor('prepared', (): void => {
        player.prepare().catch((): void => {
          if (this.reply?.expected === 'prepared') { this.reply.finish(false); }
        });
      }, 15000);
    } else {
      await player.prepare();
    }
    if (this.openCancelled) { throw new Error('Canvas video source changed'); }
    this.events.size(player.width, player.height);
    const tracks = await player.getTrackDescription();
    if (this.openCancelled) { throw new Error('Canvas video source changed'); }
    if (this.source.online && !tracks.some((track: media.MediaDescription): boolean =>
      track[media.MediaDescriptionKey.MD_KEY_TRACK_TYPE] === media.MediaType.MEDIA_TYPE_VID)) {
      throw new Error('Online media does not contain video');
    }
    this.audio = tracks.some((track: media.MediaDescription): boolean =>
      track[media.MediaDescriptionKey.MD_KEY_TRACK_TYPE] === media.MediaType.MEDIA_TYPE_AUD);
    player.videoScaleType = media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP;
    player.loop = true;
  }

  hasAudio(): boolean { return this.audio; }
  isPlaying(): boolean { return this.player?.state === 'playing'; }

  cancelOpen(): void {
    if (this.source.online) {
      this.openCancelled = true;
      this.reply?.finish(false);
    }
  }

  private requirePlayer(): media.AVPlayer {
    if (!this.player || this.closing) { throw new Error('Canvas video is unavailable'); }
    return this.player;
  }

  setVolume(value: number): Promise<void> {
    const player = this.requirePlayer();
    return this.waitFor('volume:' + value, (): void => player.setVolume(value));
  }

  async play(): Promise<void> { await this.requirePlayer().play(); }
  async pause(): Promise<void> { await this.requirePlayer().pause(); }

  private acknowledge(value: string): void {
    if (this.reply?.expected === value) { this.reply.finish(true); }
  }

  private waitFor(expected: string, command: () => void, timeout: number = 6000): Promise<void> {
    return new Promise<void>((resolve, reject): void => {
      const timer = setTimeout((): void => finish(false), timeout);
      const finish = (received: boolean): void => {
        clearTimeout(timer);
        this.reply = undefined;
        if (received) { resolve(); } else { reject(new Error('Canvas video reply missing: ' + expected)); }
      };
      this.reply = new TextureVideoReply(expected, finish);
      try { command(); } catch (_) { finish(false); }
    });
  }

  async release(): Promise<void> {
    this.closing = true;
    if (this.player) {
      await this.player.release();
      this.player = undefined;
    }
    if (this.file) {
      await fs.close(this.file);
      this.file = undefined;
    }
  }
}

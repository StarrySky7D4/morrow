import { http } from '@kit.NetworkKit';
import { musicText } from './MusicLibrary';

const endpoint = 'https://lrclib.net/api/search';
const responseBytes = 4 * 1024 * 1024;
const lyricsBytes = 49152;
export const lyricQueryBytes: number = 1024;

interface LrclibRecord {
  trackName?: string;
  artistName?: string;
  albumName?: string;
  duration?: number;
  instrumental?: boolean;
  syncedLyrics?: string | null;
  plainLyrics?: string | null;
}

export interface MusicLyricOption {
  id: string;
  title: string;
  artist: string;
  album: string;
  duration: number;
  synced: boolean;
}

export interface MusicLyricMatch extends MusicLyricOption {
  lyrics: string;
}

function label(value: string | undefined, limit: number): string {
  try {
    if (typeof value === 'string' && !/[\x00-\x1f\x7f]/.test(value) && musicText(value, limit)) { return value.trim(); }
  } catch (_) {}
  return '';
}

function fullLyrics(value: string | null | undefined): string {
  try {
    if (typeof value === 'string' && value.trim() && !/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/.test(value) &&
      musicText(value, lyricsBytes)) { return value; }
  } catch (_) {}
  return '';
}

export class MusicLyricsSearch {
  private request: http.HttpRequest | undefined = undefined;

  cancel(): void {
    const request = this.request;
    this.request = undefined;
    request?.destroy();
  }

  async search(title: string, artist: string, queryId: string): Promise<MusicLyricMatch[]> {
    const name = label(title, lyricQueryBytes);
    const by = label(artist, lyricQueryBytes);
    if (!name || this.request) { throw new Error('歌词搜索条件未确认。'); }
    const url = endpoint + '?track_name=' + encodeURIComponent(name) +
      (by ? '&artist_name=' + encodeURIComponent(by) : '');
    const request = http.createHttp();
    this.request = request;
    try {
      const response = await request.request(url, {
        method: http.RequestMethod.GET, usingCache: false, connectTimeout: 12000, readTimeout: 12000,
        expectDataType: http.HttpDataType.STRING, maxLimit: responseBytes,
        header: { 'Accept': 'application/json', 'User-Agent': 'Morrow-HMOS/0.1 (https://github.com/StarrySky7D4/morrow)' }
      });
      if (this.request !== request || response.responseCode !== 200 || typeof response.result !== 'string' ||
        !musicText(response.result, responseBytes)) { throw new Error('歌词服务应答未确认。'); }
      const records: LrclibRecord[] = JSON.parse(response.result) as LrclibRecord[];
      if (!Array.isArray(records)) { throw new Error('歌词服务应答未确认。'); }
      const matches: MusicLyricMatch[] = [];
      records.slice(0, 30).forEach((record: LrclibRecord, index: number): void => {
        if (!record || typeof record !== 'object' || record.instrumental === true) { return; }
        const title = label(record.trackName, 1024);
        const synced = fullLyrics(record.syncedLyrics);
        const lyrics = synced || fullLyrics(record.plainLyrics);
        if (!title || !lyrics) { return; }
        const duration = record.duration;
        matches.push({ id: queryId + '-' + index.toString(), title: title, artist: label(record.artistName, 1024),
          album: label(record.albumName, 1024), duration: typeof duration === 'number' && Number.isFinite(duration) && duration > 0 ?
            duration : 0, synced: !!synced, lyrics: lyrics });
      });
      return matches;
    } finally {
      if (this.request === request) { this.cancel(); }
    }
  }
}

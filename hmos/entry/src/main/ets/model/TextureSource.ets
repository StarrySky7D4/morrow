import { url } from '@kit.ArkTS';

export type TextureKind = 'image' | 'gif' | 'video';

const images: string[] = ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'];
const videos: string[] = ['mp4', 'webm', 'mov', 'mkv', 'm4v'];

export class TextureSource {
  name: string = '';
  kind: TextureKind = 'image';
  asset: string = '';
  byteLength: number = 0;
}

export class OnlineTextureSource {
  name: string = '';
  kind: TextureKind = 'image';
  url: string = '';
}

export type TextureSelection = TextureSource | OnlineTextureSource;

export class ResolvedTexture {
  token: number = 0;
  uri: string = '';
  kind: TextureKind = 'image';
  byteLength: number = 0;
  online: boolean = false;
}

export function textureExtension(name: string): string {
  const dot = name.lastIndexOf('.');
  return dot > 0 ? name.slice(dot + 1).toLowerCase() : '';
}

export function textureKind(name: string): TextureKind | undefined {
  const extension = textureExtension(name);
  if (extension === 'gif') { return 'gif'; }
  if (images.includes(extension)) { return 'image'; }
  if (videos.includes(extension)) { return 'video'; }
  return undefined;
}

export function isTrackCoverName(name: string): boolean {
  return ['png', 'jpg', 'jpeg', 'webp'].includes(textureExtension(name));
}

export function textureLimit(kind: TextureKind): number { return (kind === 'video' ? 150 : 25) * 1024 * 1024; }

export function checkedTextureSource(value: TextureSource): TextureSource {
  if (!value || typeof value !== 'object' || Object.keys(value).sort().join(',') !== 'asset,byteLength,kind,name' ||
    typeof value.name !== 'string' || value.name.length > 255 || /[\\/\u0000-\u001f\u007f]/.test(value.name) ||
    !['image', 'gif', 'video'].includes(value.kind) || value.kind !== textureKind(value.name) ||
    typeof value.asset !== 'string' || !/^[0-9a-f]{64}$/.test(value.asset) ||
    !Number.isSafeInteger(value.byteLength) || value.byteLength <= 0 || value.byteLength > textureLimit(value.kind)) {
    throw new Error('Invalid texture source');
  }
  const result = new TextureSource();
  result.name = value.name; result.kind = value.kind; result.asset = value.asset; result.byteLength = value.byteLength;
  return result;
}

export function textureAssetName(value: TextureSource): string {
  const source = checkedTextureSource(value);
  return source.asset + '.' + textureExtension(source.name);
}

export function onlineTexture(value: TextureSelection): OnlineTextureSource | undefined {
  return value && typeof value === 'object' && Object.keys(value).includes('url') ?
    value as OnlineTextureSource : undefined;
}

export function textureFromLink(address: string, kind?: TextureKind): OnlineTextureSource {
  const location = address.trim();
  if (location.length > 2048 || !/^https?:\/\/(?![^/?#]*@)[^/?#]+/i.test(location) ||
    /[\\\s\u0000-\u001f\u007f]/.test(location)) {
    throw new Error('Invalid texture link');
  }
  const parsed = url.URL.parseURL(location);
  if (!parsed.hostname || parsed.username || parsed.password || !['http:', 'https:'].includes(parsed.protocol)) {
    throw new Error('Invalid texture link');
  }
  const segment = parsed.pathname.split('/').pop() || '';
  let name = segment;
  try { name = decodeURIComponent(segment); } catch (_) { /* Keep the encoded name. */ }
  const invalidName = /[\\/\u0000-\u001f\u007f]/;
  if (invalidName.test(name) || name.length > 255) { name = segment; }
  if (!name || name.length > 255) { name = parsed.hostname; }
  const result = new OnlineTextureSource();
  result.name = name;
  result.kind = kind ?? textureKind(name) ?? 'image';
  result.url = location;
  if (!['image', 'gif', 'video'].includes(result.kind)) { throw new Error('Invalid texture link type'); }
  return result;
}

export function checkedTextureSelection(value: TextureSelection): TextureSelection {
  const selected = onlineTexture(value);
  if (!selected) { return checkedTextureSource(value as TextureSource); }
  if (Object.keys(selected).sort().join(',') !== 'kind,name,url' || typeof selected.url !== 'string' ||
    !['image', 'gif', 'video'].includes(selected.kind)) {
    throw new Error('Invalid texture link record');
  }
  const checked = textureFromLink(selected.url, selected.kind);
  if (checked.name !== selected.name || checked.url !== selected.url) { throw new Error('Invalid texture link identity'); }
  return checked;
}

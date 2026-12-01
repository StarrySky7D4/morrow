export type TextureKind = 'image' | 'gif' | 'video';

const images: string[] = ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'];
const videos: string[] = ['mp4', 'webm', 'mov', 'mkv', 'm4v'];

export class TextureSource {
  name: string = '';
  kind: TextureKind = 'image';
  asset: string = '';
  byteLength: number = 0;
}

export class ResolvedTexture {
  token: number = 0;
  uri: string = '';
  kind: TextureKind = 'image';
  byteLength: number = 0;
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

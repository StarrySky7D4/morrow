import { StoredAsset, TextValue, copyText } from './EditorDraft';
import { AssetView, storedAssetView } from './Attachments';
import { MarkdownAttachment, MarkdownImageSpan, resolveMarkdownImage } from './Markdown';

function inventory(assets: AssetView[], pins: StoredAsset[]): MarkdownAttachment[] {
  return assets.map((asset: AssetView): MarkdownAttachment => {
    const image = new MarkdownAttachment();
    image.id = asset.id; image.name = asset.name; image.kind = asset.kind;
    const pin = pins.find((item: StoredAsset): boolean => item.selection.asset_id === asset.id);
    if (pin) { image.aliases = pin.selection.aliases; }
    return image;
  });
}

function imageDestination(id: string, images: MarkdownAttachment[]): string {
  const encoded = encodeURIComponent(id).replace(/\(/g, '%28').replace(/\)/g, '%29');
  const url = 'attachment:' + encoded;
  const target = resolveMarkdownImage(url, images);
  // The published card no longer carries aliases. Its ID must resolve directly,
  // even when a different attachment has a confusing display name.
  if (!id || target.kind !== 'attachment' || target.matched_alias || target.attachment_id !== id) {
    throw new Error('DraftImageIdentity');
  }
  return url;
}

export function draftImageLink(id: string, assets: AssetView[], label: string): string {
  return '![' + label + '](' + imageDestination(id, inventory(assets, [])) + ')';
}

function adjustOffset(offset: number, start: number, end: number, length: number): number {
  if (offset <= start) { return offset; }
  if (offset >= end) { return offset + length - (end - start); }
  return start + length;
}

// Only the native Markdown parser identifies source ranges. Never search the
// entire text for an alias: the same text can appear in code, alt text or prose.
export function rebindDraftImages(input: TextValue, pins: StoredAsset[], spans: MarkdownImageSpan[]): TextValue {
  if (!Array.isArray(spans) || input.composing_start !== -1 || input.composing_end !== -1) {
    throw new Error('DraftImageSnapshot');
  }
  const images = inventory(pins.map((item: StoredAsset): AssetView => storedAssetView(item)), pins);
  const result = copyText(input);
  const parts: string[] = [];
  let seen = 0, cursor = 0, shift = 0;
  for (const span of spans) {
    if (!span || !Number.isSafeInteger(span.start) || !Number.isSafeInteger(span.end) ||
      span.start < seen || span.end <= span.start || span.end > input.text.length ||
      typeof span.href !== 'string' || !/^attachment:/i.test(span.href) ||
      input.text.slice(span.start, span.end) !== span.href) { throw new Error('DraftImageSnapshot'); }
    seen = span.end;
    const resolved = resolveMarkdownImage(span.href, images);
    if (resolved.kind === 'ambiguous') { throw new Error('DraftImageAmbiguous'); }
    if (!resolved.matched_alias) { continue; }
    const url = imageDestination(resolved.attachment_id, images);
    parts.push(input.text.slice(cursor, span.start), url);
    const start = span.start + shift, end = span.end + shift;
    result.selection_base = adjustOffset(result.selection_base, start, end, url.length);
    result.selection_extent = adjustOffset(result.selection_extent, start, end, url.length);
    shift += url.length - (span.end - span.start);
    cursor = span.end;
  }
  parts.push(input.text.slice(cursor));
  result.text = parts.join('');
  return result;
}

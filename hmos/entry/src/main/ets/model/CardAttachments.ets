import { AssetView } from './Attachments';
import { ImageReadTarget } from './VerifiedImages';
import { CardView } from './Workbench';

export function cardAttachmentLabel(assets: AssetView[], template: string): string {
  if (assets.length === 0) { return ''; }
  return template.replace(/\{(count|name)\}/g,
    (_token: string, field: string): string => field === 'count' ? assets.length.toString() : assets[0].name);
}

export function firstCardImage(assets: AssetView[]): AssetView | undefined {
  return assets.find((asset: AssetView): boolean => asset.kind === 'image' || asset.kind === 'gif');
}

export function cardCoverKey(card: CardView): string {
  return JSON.stringify([card.id, card.revision]);
}

export function cardCoverTargets(visibleCards: CardView[], byteBudget: number,
  readRequest: (asset: AssetView, card: CardView) => string): ImageReadTarget[] {
  const targets: ImageReadTarget[] = [];
  for (const card of visibleCards) {
    if (!card.favorite || card.deleted) { continue; }
    const image = firstCardImage(card.assets);
    if (!image) { continue; }
    const bytes = Number(image.byte_length);
    if (!/^[1-9][0-9]*$/.test(image.byte_length) || !Number.isSafeInteger(bytes) || bytes > byteBudget) { continue; }
    const target = new ImageReadTarget();
    try { target.request = readRequest(image, card); }
    catch (_) { continue; } // A card can be revised between query refresh and presentation.
    target.id = cardCoverKey(card);
    target.name = image.name;
    target.byte_length = image.byte_length;
    target.sha256 = image.sha256;
    targets.push(target);
    byteBudget -= bytes;
  }
  return targets;
}

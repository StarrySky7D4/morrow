import { AssetSelection, StoredAsset, validGeneration } from './EditorDraft';

export class ImportRequest {
  card_id: string = '';
  draft_id: string = '';
  operation_id: string = '';
  expected_generation: string = '0';
  name: string = '';
  kind: string = 'file';
  byte_length: string = '0';
  sha256: string = '';
}
export class ImportRecord {
  request: ImportRequest = new ImportRequest();
  asset_id: string = '';
  phase: string = 'pending';
  current_active: boolean = false;
  bytes_retained: boolean = false;
  staging_revision: string = '0';
  repeated: boolean = false;
}
export class ImportCommand {
  action: string = 'import_file';
  import_request: ImportRequest = new ImportRequest();
}
export class ImportDecisionIntent {
  request?: ImportRequest;
  operation: string = '';
  expected_generation: string = '';
  after: string = '';
}
export class ImportDecisionCommand {
  action: string = '';
  import_decision: ImportDecisionIntent = new ImportDecisionIntent();
}
export interface ImportDecision {
  request: ImportRequest;
  operation: string;
  expected_generation: string;
  status: string;
  decision_revision: string;
  committed_revision: string;
  cleanup_pending: boolean;
  cancellable: boolean;
}
export function validImportDecision(item: ImportDecision): boolean {
  const original = item?.request;
  return !!original && typeof original.card_id === 'string' && original.card_id.length > 0 &&
    typeof original.draft_id === 'string' && original.draft_id.length > 0 &&
    typeof original.operation_id === 'string' && original.operation_id.length > 0 &&
    typeof original.name === 'string' && original.name.length > 0 && typeof original.kind === 'string' &&
    validGeneration(original.byte_length) && validGeneration(original.expected_generation) &&
    /^[0-9a-f]{64}$/.test(original.sha256) && typeof item.operation === 'string' && item.operation.length > 0 &&
    validGeneration(item.expected_generation) && item.expected_generation !== '0' &&
    ['pending', 'committed', 'cancelled', 'conflict'].includes(item.status) &&
    item.decision_revision === (item.status === 'cancelled' ? '2' : '1') &&
    validGeneration(item.committed_revision) && (item.committed_revision !== '0') === (item.status === 'committed') &&
    typeof item.cleanup_pending === 'boolean' && (!item.cleanup_pending || item.status === 'committed') &&
    typeof item.cancellable === 'boolean' && (!item.cancellable || ['pending', 'conflict'].includes(item.status));
}
export function sameImportDecision(intent: ImportDecisionIntent, observed: ImportDecision): boolean {
  return validImportDecision(observed) && !!intent.request && sameImport(intent.request, observed.request) &&
    intent.operation === observed.operation && intent.expected_generation === observed.expected_generation;
}
export interface AssetView {
  id: string; name: string; kind: string; byte_length: string; sha256: string; media_type: string;
}
export function attachmentKind(name: string): string {
  const suffix = name.toLowerCase().split('.').pop() ?? '';
  if (suffix === 'gif') { return 'gif'; }
  if (['png', 'jpg', 'jpeg', 'webp', 'bmp', 'heic', 'avif'].includes(suffix)) { return 'image'; }
  if (['mp4', 'mov', 'mkv', 'webm', 'm4v', 'avi'].includes(suffix)) { return 'video'; }
  if (['mp3', 'wav', 'flac', 'm4a', 'aac', 'ogg', 'opus', 'wma', 'ape', 'aif', 'aiff', 'alac',
    'wv', 'dsf', 'dff', 'mp2', 'ac3', 'dts', 'au'].includes(suffix)) { return 'audio'; }
  return 'file';
}

export function attachmentPreviewKind(asset: AssetView): string {
  if (asset.kind !== 'file') { return asset.kind; }
  if (asset.name.toLowerCase().endsWith('.pdf')) { return 'pdf'; }
  if (asset.name.toLowerCase().endsWith('.docx')) { return 'docx'; }
  if (asset.name.toLowerCase().endsWith('.xlsx')) { return 'xlsx'; }
  // Older imports stored some playable suffixes as ordinary files.
  const inferred = attachmentKind(asset.name);
  return inferred === 'audio' || inferred === 'video' ? inferred : asset.kind;
}

export function storedAssetView(pin: StoredAsset): AssetView {
  return { id: pin.selection.asset_id, name: pin.display_name, kind: attachmentKind(pin.display_name),
    byte_length: pin.byte_length, sha256: pin.sha256, media_type: pin.media_type };
}
export function sameImport(a: ImportRequest, b: ImportRequest): boolean {
  return a.card_id === b.card_id && a.draft_id === b.draft_id && a.operation_id === b.operation_id &&
    a.expected_generation === b.expected_generation && a.name === b.name && a.kind === b.kind &&
    a.byte_length === b.byte_length && a.sha256 === b.sha256;
}
export function selectedImport(record: ImportRecord, request: ImportRequest): AssetSelection {
  if (!sameImport(record.request, request) || record.phase !== 'ready' || !record.current_active ||
    !record.bytes_retained || !record.asset_id || !/^[0-9a-f]{64}$/.test(request.sha256)) {
    throw new Error('附件尚未确认可选，原导入记录已保留。');
  }
  const selected = new AssetSelection(); selected.origin = 2; selected.asset_id = record.asset_id;
  return selected;
}
export function attachmentSize(bytes: string): string {
  const value = Number(bytes);
  return value < 1024 ? bytes + ' B' : value < 1024 * 1024 ? (value / 1024).toFixed(1) + ' KiB' :
    (value / (1024 * 1024)).toFixed(1) + ' MiB';
}
// Use the same MaterialIcons glyphs as Flutter AttachmentTile.
export function attachmentIcon(asset: AssetView): number {
  const kind = attachmentPreviewKind(asset);
  if (kind === 'image' || kind === 'gif') { return 0xf120; }
  if (kind === 'video') { return 0xf1f5; }
  if (kind === 'audio') { return 0xeea6; }
  const suffix = asset.name.toLowerCase().split('.').pop() ?? '';
  return ['blend', 'obj', 'fbx', 'stl', 'dwg', 'dxf', 'step', 'stp'].includes(suffix) ? 0xf497 : 0xf12d;
}
export function attachmentDetails(asset: AssetView): string {
  const dot = asset.name.lastIndexOf('.');
  const extension = dot > 0 ? asset.name.slice(dot + 1).toUpperCase() : '';
  const bytes = Number(asset.byte_length);
  const mebibyte = 1024 * 1024;
  const tenths = Math.floor((bytes * 10 + mebibyte / 2) / mebibyte);
  const size = bytes >= mebibyte ? Math.floor(tenths / 10) + '.' + (tenths % 10) + ' MB' :
    Math.ceil(bytes / 1024) + ' KB';
  return (extension ? extension + ' · ' : '') + size;
}

export function attachmentPreviewable(asset: AssetView): boolean {
  return ['image', 'gif', 'audio', 'video', 'pdf', 'docx', 'xlsx'].includes(attachmentPreviewKind(asset));
}

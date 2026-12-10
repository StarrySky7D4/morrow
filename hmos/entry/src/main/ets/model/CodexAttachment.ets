import native from 'libmorrow.so';
import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import { pdfService } from '@kit.PDFKit';
import { AttachmentFiles, ATTACHMENT_EXPORT_LIMIT, VerifiedPreview } from './AttachmentFiles';
import { AssetView } from './Attachments';
import { CardView, workbench } from './Workbench';
import { scalarPrefix } from './CodexText';

export interface CodexAttachmentPage {
  text: string;
  next_offset: number | null;
  characters?: number;
  pages?: number;
  image?: string;
  text_preview_truncated?: boolean;
}
export type ReadCodexAttachment = (card: CardView, asset: AssetView, offset: number, imageBudget: number) => Promise<CodexAttachmentPage>;

interface AttachmentRequest {
  action: string;
  id: string;
  source: string;
  generation: string;
  attachment_id: string;
  codex_attachment_offset?: number;
}
interface TextReply { ok: boolean; error: string; codex_attachment?: CodexAttachmentPage; }
interface PdfRequest {
  byte_length: number; sha256: string; offset: number; image_budget: number; include_ocr_source?: boolean; attachment_view?: boolean;
}
export interface PdfPreview {
  text: string; pages: number; next_offset: number | null; image: string; text_preview_truncated: boolean; ocr_jpeg?: string;
}
interface PdfReply { ok: boolean; error?: string; page?: PdfPreview; }
export interface PdfTextHit { page: number; start: number; end: number; }
export interface PdfTextSearchResult { pages: number; hits: PdfTextHit[]; incomplete: boolean; pages_without_text: number[]; }
export interface PdfOpticalText { text: string; truncated: boolean; }
interface PdfTextSearchReply { ok: boolean; error?: string; search?: PdfTextSearchResult; }
interface PdfSearchOffset { start: number; end: number; }

const imageExtensions: string[] = ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'tif', 'tiff'];
const maxImagePixels: number = 48000000;
const previewSide: number = 1600;
const pdfTextPreview: number = 2800;
const pdfViewerTextLimit: number = 64 * 1024;
const pdfViewerTextUnits: number = 2 * pdfViewerTextLimit;
export const pdfSearchHitLimit: number = 256;
const pdfWhitespace: RegExp = /\p{White_Space}/u;
const jpegDataPrefix: string = 'data:image/jpeg;base64,';
const ocrJpegLimit: number = 2 * 1024 * 1024;
const ocrTimeoutMs: number = 15000;
let ocrInProgress: boolean = false;

function dataUrl(mime: string, bytes: Uint8Array): string {
  return 'data:' + mime + ';base64,' + new util.Base64Helper().encodeToStringSync(bytes);
}

function previewSize(size: image.Size, upscale: boolean): image.Size {
  const scale = previewSide / Math.max(size.width, size.height);
  const ratio = upscale ? scale : Math.min(1, scale);
  return { width: Math.max(1, Math.round(size.width * ratio)), height: Math.max(1, Math.round(size.height * ratio)) };
}

async function packPreview(size: image.Size, imageBudget: number,
  render: (size: image.Size) => Promise<image.PixelMap>, retainOriginal?: (jpeg: ArrayBuffer) => void): Promise<string> {
  if (!Number.isFinite(size.width) || !Number.isFinite(size.height) || size.width <= 0 || size.height <= 0) {
    throw new Error('CodexAttachmentImageInvalid');
  }
  const packer = image.createImagePacker();
  try {
    let dimensions = previewSize(size, !!retainOriginal);
    for (;;) {
      const frame = await render(dimensions);
      try {
        const bytes = await packer.packToData(frame, { format: 'image/jpeg', quality: 82 });
        if (retainOriginal) { retainOriginal(bytes); retainOriginal = undefined; }
        if (bytes.byteLength > 0 && bytes.byteLength <= imageBudget) {
          return dataUrl('image/jpeg', new Uint8Array(bytes));
        }
      } finally { await frame.release(); }
      if (dimensions.width === 1 && dimensions.height === 1) { throw new Error('CodexAttachmentImageBudget'); }
      dimensions = { width: Math.max(1, Math.floor(dimensions.width * .72)), height: Math.max(1, Math.floor(dimensions.height * .72)) };
    }
  } finally { await packer.release(); }
}

async function readSmallImage(fd: number, size: number): Promise<Uint8Array> {
  const bytes = new Uint8Array(size);
  for (let offset = 0; offset < size;) {
    const next = new ArrayBuffer(size - offset);
    const count = await fs.read(fd, next, { offset, length: next.byteLength });
    if (!Number.isSafeInteger(count) || count <= 0 || count > next.byteLength) { throw new Error('CodexAttachmentImageInvalid'); }
    bytes.set(new Uint8Array(next, 0, count), offset);
    offset += count;
  }
  return bytes;
}

async function readImage(path: string, bytes: number, imageBudget: number): Promise<CodexAttachmentPage> {
  const file = await fs.open(path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
  try {
    const source = image.createImageSource(file.fd);
    try {
      const info = await source.getImageInfo(0);
      const size = info.size;
      if (size.width <= 0 || size.height <= 0 || size.width * size.height > maxImagePixels) {
        throw new Error('CodexAttachmentImageInvalid');
      }
      if (bytes <= imageBudget && size.width <= 2048 && size.height <= 2048 &&
        ['image/png', 'image/jpeg', 'image/webp'].includes(info.mimeType)) {
        return { image: dataUrl(info.mimeType, await readSmallImage(file.fd, bytes)), text: '', next_offset: null };
      }
      const preview = await packPreview(size, imageBudget,
        (dimensions: image.Size): Promise<image.PixelMap> => source.createPixelMap({ index: 0, desiredSize: dimensions }));
      return { image: preview, text: '', next_offset: null };
    } finally { await source.release(); }
  } finally { await fs.close(file); }
}

async function readPdf(path: string, offset: number, imageBudget: number, includeOcrSource: boolean): Promise<PdfPreview> {
  const document = new pdfService.PdfDocument();
  if (document.loadDocument(path, '') !== pdfService.ParseResult.PARSE_SUCCESS) { throw new Error('CodexAttachmentPdfUnreadable'); }
  try {
    const count = document.getPageCount();
    if (!Number.isSafeInteger(count) || offset >= count) { throw new Error('CodexAttachmentPdfPageInvalid'); }
    const page = document.getPage(offset);
    try {
      const size: image.Size = { width: page.getWidth(), height: page.getHeight() };
      const matrix = new pdfService.PdfMatrix();
      matrix.x = 0; matrix.y = 0; matrix.width = size.width; matrix.height = size.height; matrix.rotate = 0;
      let text = '';
      try { text = page.getTextContent(); } catch (_) { /* Rendering still supplies the page when text extraction fails. */ }
      let ocrJpeg: string | undefined;
      const retainOriginal = includeOcrSource && !text.trim() ? (jpeg: ArrayBuffer): void => {
        if (jpeg.byteLength > 0 && jpeg.byteLength <= ocrJpegLimit) {
          ocrJpeg = new util.Base64Helper().encodeToStringSync(new Uint8Array(jpeg));
        }
      } : undefined;
      const preview = await packPreview(size, imageBudget, async (dimensions: image.Size): Promise<image.PixelMap> =>
        page.getAreaPixelMap(matrix, dimensions.width, dimensions.height, false, true), retainOriginal);
      const prefix = scalarPrefix(text, pdfTextPreview);
      return { image: preview, text: text.slice(0, prefix.end), pages: count,
        next_offset: offset + 1 < count ? offset + 1 : null, text_preview_truncated: prefix.end < text.length, ocr_jpeg: ocrJpeg };
    } finally { page.release(); }
  } finally { document.releaseDocument(); }
}

async function readPortablePdf(path: string, expected: PdfRequest): Promise<PdfPreview> {
  const file = await fs.open(path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
  try {
    const reply = JSON.parse(await native.codexPdf(JSON.stringify(expected), file.fd)) as PdfReply;
    const page = reply.page;
    if (!reply.ok || !page) { throw new Error(reply.error || 'CodexAttachmentPdfUnreadable'); }
    if (!Number.isSafeInteger(page.pages) || page.pages <= expected.offset ||
      page.next_offset !== (expected.offset + 1 < page.pages ? expected.offset + 1 : null) ||
      typeof page.text !== 'string' || page.text.length > (expected.attachment_view ? pdfViewerTextUnits : 2 * pdfTextPreview) ||
      typeof page.text_preview_truncated !== 'boolean' ||
      typeof page.image !== 'string' || !page.image.startsWith(jpegDataPrefix) ||
      page.image.length > jpegDataPrefix.length + 4 * Math.ceil(expected.image_budget / 3)) {
      throw new Error('CodexAttachmentPdfUnreadable');
    }
    return page;
  } finally { await fs.close(file); }
}

function attachmentPdfLength(preview: VerifiedPreview): number {
  const length = Number(preview.byte_length);
  if (preview.purpose !== 'dialog' || !Number.isSafeInteger(length) || length < 1 || length > ATTACHMENT_EXPORT_LIMIT ||
    !/^[0-9a-f]{64}$/.test(preview.sha256)) {
    throw new Error('CodexAttachmentPdfUnreadable');
  }
  return length;
}

export async function readAttachmentPdfPage(preview: VerifiedPreview, page: number): Promise<PdfPreview> {
  if (!Number.isSafeInteger(page) || page < 0) { throw new Error('CodexAttachmentPdfUnreadable'); }
  return readPortablePdf(preview.path, { byte_length: attachmentPdfLength(preview), sha256: preview.sha256, offset: page,
    image_budget: 2 * 1024 * 1024, attachment_view: true });
}

export async function searchAttachmentPdf(preview: VerifiedPreview, query: string): Promise<PdfTextSearchResult> {
  if (!query.trim() || Array.from(query).length > 120) { throw new Error('InvalidRequest'); }
  const request = JSON.stringify({ byte_length: attachmentPdfLength(preview), sha256: preview.sha256, query });
  const file = await fs.open(preview.path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
  try {
    const reply = JSON.parse(await native.attachmentPdfSearch(request, file.fd)) as PdfTextSearchReply;
    const result = reply.search;
    if (!reply.ok || !result || !Number.isSafeInteger(result.pages) || result.pages < 1 ||
      !Array.isArray(result.hits) || result.hits.length > pdfSearchHitLimit || typeof result.incomplete !== 'boolean' ||
      !Array.isArray(result.pages_without_text) || result.pages_without_text.length > result.pages) {
      throw new Error(reply.error || 'CodexAttachmentPdfUnreadable');
    }
    let previousPage = -1, previousStart = -1;
    for (const hit of result.hits) {
      if (!hit || !Number.isSafeInteger(hit.page) || hit.page < 0 || hit.page >= result.pages ||
        !Number.isSafeInteger(hit.start) || !Number.isSafeInteger(hit.end) || hit.start < 0 ||
        hit.end <= hit.start || hit.end > pdfViewerTextUnits ||
        hit.page < previousPage || (hit.page === previousPage && hit.start < previousStart)) {
        throw new Error('CodexAttachmentPdfUnreadable');
      }
      previousPage = hit.page; previousStart = hit.start;
    }
    previousPage = -1;
    for (const page of result.pages_without_text) {
      if (!Number.isSafeInteger(page) || page <= previousPage || page >= result.pages) {
        throw new Error('CodexAttachmentPdfUnreadable');
      }
      previousPage = page;
    }
    return result;
  } finally { await fs.close(file); }
}

// Match the Rust text-layer search while retaining offsets in the recognized text.
function searchablePdfText(text: string, offsets: PdfSearchOffset[]): string {
  let normalized = '', start = 0;
  for (const scalar of text) {
    const end = start + scalar.length;
    const lowered = pdfWhitespace.test(scalar) ? ' ' : scalar.toLowerCase();
    if (lowered === ' ' && normalized.endsWith(' ')) {
      offsets[offsets.length - 1].end = end;
    } else {
      const offset: PdfSearchOffset = { start, end };
      for (let unit = 0; unit < lowered.length; unit++) { offsets.push(offset); }
      normalized += lowered;
    }
    start = end;
  }
  return normalized;
}

export function findOpticalPdfText(text: string, query: string, page: number): PdfTextHit[] {
  const pattern = searchablePdfText(query, []).trim();
  if (!pattern) { return []; }
  const offsets: PdfSearchOffset[] = [];
  const normalized = searchablePdfText(text, offsets);
  const hits: PdfTextHit[] = [];
  for (let index = normalized.indexOf(pattern); index >= 0; index = normalized.indexOf(pattern, index + pattern.length)) {
    const start = offsets[index].start, end = offsets[index + pattern.length - 1].end;
    const previous = hits[hits.length - 1];
    if (previous?.start === start && previous.end === end) { continue; }
    hits.push({ page, start, end });
    if (hits.length > pdfSearchHitLimit) { break; }
  }
  return hits;
}

export function canRecognizePdfText(): boolean { return canIUse('SystemCapability.AI.OCR.TextRecognition'); }

async function readOpticalText(jpeg: string): Promise<string | undefined> {
  try {
    const bytes = new util.Base64Helper().decodeSync(jpeg);
    if (bytes.byteLength === 0 || bytes.byteLength > ocrJpegLimit) { return undefined; }
    const source = image.createImageSource(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
    try {
      const info = await source.getImageInfo(0);
      const size = info.size;
      if (size.width <= 100 || size.height <= 100 || size.width > previewSide || size.height > previewSide) { return undefined; }
      const pixelMap = await source.createPixelMap({ desiredPixelFormat: image.PixelMapFormat.RGBA_8888 });
      try {
        if (!await textRecognition.init()) { return undefined; }
        try {
          const result = await textRecognition.recognizeText({ pixelMap });
          return result.value.replace(/\u0000/g, '').trim();
        } finally { await textRecognition.release().catch((): void => {}); }
      } finally { await pixelMap.release(); }
    } finally { await source.release(); }
  } catch (_) { return undefined; }
  finally { ocrInProgress = false; }
}

async function recognizeOpticalText(jpeg: string): Promise<string | undefined> {
  if (ocrInProgress || !jpeg.length || jpeg.length > 4 * Math.ceil(ocrJpegLimit / 3)) { return undefined; }
  ocrInProgress = true;
  // Keep the recognition service and pixel map owned by the original call if it outlasts the preview.
  let timer = -1;
  try {
    const timeout = new Promise<string | undefined>((resolve): void => {
      timer = setTimeout((): void => resolve(undefined), ocrTimeoutMs);
    });
    return await Promise.race([readOpticalText(jpeg), timeout]);
  } finally { clearTimeout(timer); }
}

export async function recognizeAttachmentPdfPage(pageImage: string): Promise<PdfOpticalText | undefined> {
  if (!canRecognizePdfText() || !pageImage.startsWith(jpegDataPrefix)) { return undefined; }
  const text = await recognizeOpticalText(pageImage.slice(jpegDataPrefix.length));
  if (text === undefined) { return undefined; }
  const prefix = scalarPrefix(text, pdfViewerTextLimit);
  return { text: text.slice(0, prefix.end), truncated: prefix.end < text.length };
}

async function withOpticalText(page: PdfPreview, includeOcrSource: boolean): Promise<CodexAttachmentPage> {
  const result: CodexAttachmentPage = { text: page.text, image: page.image, pages: page.pages, next_offset: page.next_offset,
    text_preview_truncated: page.text_preview_truncated };
  if (includeOcrSource && !result.text.trim() && typeof page.ocr_jpeg === 'string') {
    const text = await recognizeOpticalText(page.ocr_jpeg);
    if (text) {
      const prefix = scalarPrefix(text, pdfTextPreview);
      result.text = text.slice(0, prefix.end);
      result.text_preview_truncated = prefix.end < text.length;
    }
  }
  return result;
}

async function readText(request: AttachmentRequest, offset: number): Promise<CodexAttachmentPage> {
  request.action = 'codex_attachment_text'; request.codex_attachment_offset = offset;
  const reply = JSON.parse(await workbench.sendRaw(JSON.stringify(request))) as TextReply;
  const page = reply.codex_attachment;
  if (!reply.ok || !page || typeof page.text !== 'string' || !Number.isSafeInteger(page.characters) || page.characters! < 0) {
    throw new Error(reply.error || 'CodexAttachmentTextInvalid');
  }
  const count = Math.min(2400, Math.max(0, page.characters! - offset));
  if (scalarPrefix(page.text, count + 1).characters !== count ||
    page.next_offset !== (offset + count < page.characters! ? offset + count : null)) {
    throw new Error('CodexAttachmentTextInvalid');
  }
  // Copy the checked text-only fields from the bridge.
  return { text: page.text, next_offset: page.next_offset, characters: page.characters };
}

export async function readCodexAttachment(files: AttachmentFiles, card: CardView, asset: AssetView, offset: number,
  imageBudget: number): Promise<CodexAttachmentPage> {
  const length = Number(asset.byte_length);
  if (!Number.isSafeInteger(length) || length < 0 || length > ATTACHMENT_EXPORT_LIMIT || !/^[0-9a-f]{64}$/.test(asset.sha256)) {
    throw new Error('CodexAttachmentTooLarge');
  }
  const request: AttachmentRequest = { action: 'attachment_export', id: card.id, source: card.source,
    generation: card.revision, attachment_id: asset.id };
  const extension = asset.name.includes('.') ? asset.name.split('.').pop()!.toLowerCase() : '';
  if (extension !== 'pdf' && !imageExtensions.includes(extension)) { return readText(request, offset); }
  if (extension !== 'pdf' && offset !== 0) { throw new Error('CodexAttachmentImageOffset'); }
  if (!Number.isSafeInteger(imageBudget) || imageBudget < 800) { throw new Error('CodexAttachmentImageBudget'); }
  const verified = await files.previewFile(JSON.stringify(request), asset.name,
    (wire: string, fd: number): Promise<string> => workbench.exportFd(wire, fd), 'codex', asset.byte_length, asset.sha256);
  try {
    if (extension !== 'pdf') { return await readImage(verified.path, length, imageBudget); }
    const includeOcrSource = !ocrInProgress && canRecognizePdfText();
    const location: PdfRequest = { byte_length: length, sha256: asset.sha256, offset, image_budget: imageBudget };
    if (includeOcrSource) { location.include_ocr_source = true; }
    const page = canIUse('SystemCapability.OfficeService.PDFService.Core') ?
      await readPdf(verified.path, offset, imageBudget, includeOcrSource) : await readPortablePdf(verified.path, location);
    return await withOpticalText(page, includeOcrSource);
  } finally { await files.releasePreview(verified.token); }
}

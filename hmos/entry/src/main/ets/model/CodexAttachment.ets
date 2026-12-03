import native from 'libmorrow.so';
import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { pdfService } from '@kit.PDFKit';
import { AttachmentFiles, ATTACHMENT_EXPORT_LIMIT } from './AttachmentFiles';
import { AssetView } from './Attachments';
import { CardView, workbench } from './Workbench';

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
interface ScalarPrefix { end: number; characters: number; }
interface PdfRequest { byte_length: number; sha256: string; offset: number; image_budget: number; }
interface PdfPreview { text: string; pages: number; next_offset: number | null; image: string; text_preview_truncated: boolean; }
interface PdfReply { ok: boolean; error?: string; page?: PdfPreview; }

const imageExtensions: string[] = ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'tif', 'tiff'];
const maxImagePixels: number = 48000000;
const previewSide: number = 1600;
const pdfTextPreview: number = 2800;

function scalarPrefix(text: string, limit: number): ScalarPrefix {
  // ArkTS can split a surrogate pair when turning a string into an array.
  let end = 0;
  let characters = 0;
  while (end < text.length && characters < limit) {
    const first = text.charCodeAt(end++);
    if (first >= 0xd800 && first <= 0xdbff && end < text.length) {
      const second = text.charCodeAt(end);
      if (second >= 0xdc00 && second <= 0xdfff) { end++; }
    }
    characters++;
  }
  return { end, characters };
}

function dataUrl(mime: string, bytes: Uint8Array): string {
  return 'data:' + mime + ';base64,' + new util.Base64Helper().encodeToStringSync(bytes);
}

function sizeAtMost(size: image.Size, width: number): image.Size {
  const ratio = Math.min(1, width / Math.max(size.width, size.height));
  return { width: Math.max(1, Math.round(size.width * ratio)), height: Math.max(1, Math.round(size.height * ratio)) };
}

async function packPreview(size: image.Size, imageBudget: number,
  render: (size: image.Size) => Promise<image.PixelMap>): Promise<string> {
  if (!Number.isFinite(size.width) || !Number.isFinite(size.height) || size.width <= 0 || size.height <= 0) {
    throw new Error('CodexAttachmentImageInvalid');
  }
  const packer = image.createImagePacker();
  try {
    let dimensions = sizeAtMost(size, previewSide);
    for (;;) {
      const frame = await render(dimensions);
      try {
        const bytes = await packer.packToData(frame, { format: 'image/jpeg', quality: 82 });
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

async function readPdf(path: string, offset: number, imageBudget: number): Promise<CodexAttachmentPage> {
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
      const preview = await packPreview(size, imageBudget, async (dimensions: image.Size): Promise<image.PixelMap> =>
        page.getAreaPixelMap(matrix, dimensions.width, dimensions.height, false, true));
      let text = '';
      try { text = page.getTextContent(); } catch (_) { /* Rendering still supplies the page when text extraction fails. */ }
      const prefix = scalarPrefix(text, pdfTextPreview);
      return { image: preview, text: text.slice(0, prefix.end), pages: count,
        next_offset: offset + 1 < count ? offset + 1 : null, text_preview_truncated: prefix.end < text.length };
    } finally { page.release(); }
  } finally { document.releaseDocument(); }
}

async function readPortablePdf(path: string, expected: PdfRequest): Promise<CodexAttachmentPage> {
  const file = await fs.open(path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
  try {
    const reply = JSON.parse(await native.codexPdf(JSON.stringify(expected), file.fd)) as PdfReply;
    const page = reply.page;
    if (!reply.ok || !page) { throw new Error(reply.error || 'CodexAttachmentPdfUnreadable'); }
    const jpeg = 'data:image/jpeg;base64,';
    if (!Number.isSafeInteger(page.pages) || page.pages <= expected.offset ||
      page.next_offset !== (expected.offset + 1 < page.pages ? expected.offset + 1 : null) ||
      typeof page.text !== 'string' || typeof page.text_preview_truncated !== 'boolean' ||
      typeof page.image !== 'string' || !page.image.startsWith(jpeg) ||
      page.image.length > jpeg.length + 4 * Math.ceil(expected.image_budget / 3)) {
      throw new Error('CodexAttachmentPdfUnreadable');
    }
    return page;
  } finally { await fs.close(file); }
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
    if (canIUse('SystemCapability.OfficeService.PDFService.Core')) {
      return await readPdf(verified.path, offset, imageBudget);
    }
    return await readPortablePdf(verified.path, { byte_length: length, sha256: asset.sha256, offset, image_budget: imageBudget });
  } finally { await files.releasePreview(verified.token); }
}

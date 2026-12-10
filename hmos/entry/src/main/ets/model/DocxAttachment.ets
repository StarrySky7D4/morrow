import native from 'libmorrow.so';
import { fileIo as fs } from '@kit.CoreFileKit';
import { ATTACHMENT_EXPORT_LIMIT, VerifiedPreview } from './AttachmentFiles';
import { MarkdownAttachment, MarkdownBlock, MarkdownCell, MarkdownDoc, MarkdownRow, MarkdownRun, validMarkdownDoc } from './Markdown';
import { VerifiedImageView } from './VerifiedImages';

interface DocxImage { id: string; uri: string; }
interface DocxPage {
  document: MarkdownDoc; images: DocxImage[]; next_offset: number | null; omitted: boolean;
}
interface DocxReply { ok: boolean; page?: DocxPage; }

export interface DocxPageView {
  document: MarkdownDoc;
  attachments: MarkdownAttachment[];
  images: VerifiedImageView[];
  nextOffset: number | null;
  omitted: boolean;
}

const docxBlocksPerRead: number = 48;
const imageBase64Budget: number = 8 * 1024 * 1024;
const docxReplyLimit: number = 12 * 1024 * 1024;
const docxImageId: RegExp = /^docx-[0-9a-f]{64}$/;
const docxImageUri: RegExp = /^data:image\/(?:png|jpeg);base64,[A-Za-z0-9+/]+={0,2}$/;

function validRuns(runs: MarkdownRun[], images: Set<string>): boolean {
  return runs.every((run: MarkdownRun): boolean =>
    run.image ? run.href.startsWith('attachment:') && images.has(run.href.slice('attachment:'.length)) : run.href === '');
}

export async function readAttachmentDocx(preview: VerifiedPreview, offset: number): Promise<DocxPageView> {
  const length = Number(preview.byte_length);
  if (preview.purpose !== 'dialog' || !preview.name.toLowerCase().endsWith('.docx') ||
    !Number.isSafeInteger(length) || length < 1 || length > ATTACHMENT_EXPORT_LIMIT ||
    !Number.isSafeInteger(offset) || offset < 0 || !/^[0-9a-f]{64}$/.test(preview.sha256)) {
    throw new Error('DocxAttachmentUnreadable');
  }
  const file = await fs.open(preview.path, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
  try {
    const wire = await native.attachmentDocx(JSON.stringify({ byte_length: length, sha256: preview.sha256, offset }), file.fd);
    if (wire.length > docxReplyLimit) { throw new Error('DocxAttachmentUnreadable'); }
    const reply = JSON.parse(wire) as DocxReply;
    const page = reply.page;
    if (!reply.ok || !page || !validMarkdownDoc(page.document) || page.document.blocks.length > docxBlocksPerRead ||
      (page.next_offset !== null && (!page.document.blocks.length || page.next_offset !== offset + page.document.blocks.length)) ||
      typeof page.omitted !== 'boolean' || !Array.isArray(page.images)) {
      throw new Error('DocxAttachmentUnreadable');
    }
    const ids = new Set<string>();
    const attachments: MarkdownAttachment[] = [];
    const images: VerifiedImageView[] = [];
    let base64Length = 0;
    for (const image of page.images) {
      if (!image || typeof image.id !== 'string' || !docxImageId.test(image.id) || ids.has(image.id) ||
        typeof image.uri !== 'string' || !docxImageUri.test(image.uri)) {
        throw new Error('DocxAttachmentUnreadable');
      }
      base64Length += image.uri.length - image.uri.indexOf(',') - 1;
      if (base64Length > imageBase64Budget + 4 * page.images.length) { throw new Error('DocxAttachmentUnreadable'); }
      ids.add(image.id);
      const attachment = new MarkdownAttachment();
      attachment.id = image.id; attachment.name = image.id; attachment.kind = 'image';
      attachments.push(attachment);
      const view = new VerifiedImageView();
      view.id = image.id; view.path = image.id; view.uri = image.uri; view.phase = 'ready';
      images.push(view);
    }
    for (const block of page.document.blocks) {
      if (!['paragraph', 'heading', 'table'].includes(block.kind) || !validRuns(block.runs, ids) ||
        !block.rows.every((row: MarkdownRow): boolean => row.cells.every((cell: MarkdownCell): boolean => validRuns(cell.runs, ids)))) {
        throw new Error('DocxAttachmentUnreadable');
      }
    }
    return { document: page.document, attachments, images, nextOffset: page.next_offset, omitted: page.omitted };
  } finally { await fs.close(file); }
}

function plainRuns(runs: MarkdownRun[]): string { return runs.map((run: MarkdownRun): string => run.text).join(''); }

export function docxPageText(doc: MarkdownDoc): string {
  return doc.blocks.map((block: MarkdownBlock): string => block.kind === 'table'
    ? block.rows.map((row: MarkdownRow): string => row.cells.map((cell: MarkdownCell): string => plainRuns(cell.runs)).join('\t')).join('\n')
    : (block.marker ? block.marker + ' ' : '') + plainRuns(block.runs)).join('\n');
}

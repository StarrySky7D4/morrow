import { NodeContent } from '@kit.ArkUI';
export const request: (input: string) => Promise<string>;
export const requestChangesPage: (input: string, submission: string) => Promise<string>;
export const stopChangesPage: (submission: string) => boolean;
/** Pure Unicode16 extended-grapheme field validation. Preserves UTF16 positions;
 * JSON input is {field, text}. No Store mutation, IME completion or truncation. */
export const editorField: (input: string) => Promise<string>;
/** Returns the next UTF-16 caret offset, or -1 if the text or offset is invalid. */
export const editorSelectionBoundary: (text: string, offset: number, forward: boolean, word: boolean) => number;
/** Pure Windows Flutter input proposal for complete old/new TextValues.
 * Preserves raw caller input; owner/IME epoch and business saving are separate. */
export const editorInput: (input: string) => Promise<string>;
/** Duplicates caller FDs synchronously. Rust consumes only the duplicates. */
export const prepareFile: (sourceFd: number, destinationFd: number, maxBytes: number) => Promise<string>;
/** Captures music within 150 MiB and decodes a recognized container when a format is supplied. */
export const prepareMusicFile: (sourceFd: number, destinationFd: number, maxBytes: number, containerFormat?: number) => Promise<string>;
/** Validates the complete private SFNT file and returns its length and digest. */
export const inspectFont: (fd: number) => Promise<string>;
export const importFile: (input: string, sourceFd: number) => Promise<string>;
/** Write into an app-private verification file before exposing a picker URI. */
export const exportFile: (input: string, destinationFd: number) => Promise<string>;
export const librarySnapshot: (input: string, destinationFd: number, appearance: string) => Promise<string>;
export const codexPdf: (input: string, verifiedPdfFd: number) => Promise<string>;
export const attachmentPdfSearch: (input: string, verifiedPdfFd: number) => Promise<string>;
export const attachmentDocx: (input: string, verifiedDocxFd: number) => Promise<string>;
export const attachmentXlsx: (input: string, verifiedXlsxFd: number) => Promise<string>;
/** Hash-bound inert conversion from an immutable private source spool. */
export const clipboardConvert: (input: string, sourceFd: number) => Promise<string>;
/** Rechecks the complete source and writes one declared image through owned FD duplicates. */
export const clipboardImage: (input: string, sourceFd: number, destinationFd: number, maxBytes: number) => Promise<string>;
export const renderPreview: (content: NodeContent, title: string, detail: string, dark: boolean) => void;
export const releasePreview: (content: NodeContent) => void;


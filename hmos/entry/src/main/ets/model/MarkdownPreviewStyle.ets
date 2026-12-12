import { MarkdownBlock, MarkdownRun } from './Markdown';

export interface MarkdownTextStyle {
  size: number;
  weight: number;
  lineHeight: number;
  letterSpacing: number;
}

// Windows test.58 IdeaMarkdown overrides the paragraph, h1, h2 and code.
// flutter_markdown_plus 1.0.12 merges these with Material 3's text theme.
export const markdownParagraph: MarkdownTextStyle = { size: 13, weight: 400, lineHeight: 13 * 1.8, letterSpacing: .25 };
export const markdownCode: MarkdownTextStyle = { size: 12, weight: 400, lineHeight: 12 * 1.43, letterSpacing: .25 };
export const markdownBody: MarkdownTextStyle = { size: 13, weight: 400, lineHeight: 13 * 1.43, letterSpacing: .25 };
export const markdownTableHead: MarkdownTextStyle = { size: 13, weight: 600, lineHeight: 13 * 1.43, letterSpacing: .25 };
const heading1: MarkdownTextStyle = { size: 25, weight: 700, lineHeight: 25 * 1.33, letterSpacing: 0 };
const heading2: MarkdownTextStyle = { size: 21, weight: 600, lineHeight: 21 * 1.27, letterSpacing: 0 };
const heading3: MarkdownTextStyle = { size: 16, weight: 500, lineHeight: 16 * 1.5, letterSpacing: .15 };
const heading4To6: MarkdownTextStyle = { size: 16, weight: 400, lineHeight: 16 * 1.5, letterSpacing: .5 };

export function markdownBlockStyle(block: MarkdownBlock): MarkdownTextStyle {
  if (block.kind === 'code') { return markdownCode; }
  if (block.quote > 0) { return markdownBody; }
  if (block.kind !== 'heading') { return markdownParagraph; }
  if (block.level <= 1) { return heading1; }
  if (block.level === 2) { return heading2; }
  if (block.level === 3) { return heading3; }
  return heading4To6;
}

export function markdownCellAlignment(value: string | undefined, header: boolean): string {
  if (value === 'left' || value === 'center' || value === 'right') { return value; }
  return header ? 'center' : 'left';
}

export function markdownCodeText(runs: MarkdownRun[]): string {
  // The parser includes the line ending before the closing fence. Keep
  // additional blank lines and spaces, as MarkdownWidget.formatText does.
  return runs.map((run: MarkdownRun): string => run.text).join('').replace(/\n$/, '');
}

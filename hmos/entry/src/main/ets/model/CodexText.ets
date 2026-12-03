interface ScalarPrefix { end: number; characters: number; }

export function scalarPrefix(text: string, limit: number, start: number = 0): ScalarPrefix {
  // ArkTS may expand a string into UTF-16 units when passed to Array.from.
  let end = start;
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

export const codexInlineQuestionLimit: number = 1800;

export function codexQuestionPreview(text: string): string {
  return text.length <= codexInlineQuestionLimit ? text : text.slice(0, scalarPrefix(text, 420).end) + '…';
}

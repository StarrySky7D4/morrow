import { TipItem, TipTexts, defaultDailyTipIds, maxTipTextLength, normalizeTipTexts } from './Appearance';
import { uiText } from './UiStrings';

const cornerDefaults: string[] = [
  '不必每个想法都有用\n有些只是让今天更有趣。',
  '先写下来，再慢慢想\n灵感不必一次就完整。',
  '留一点空白给自己\n好奇心也需要呼吸。',
  '今天试一点新东西\n小小的偏离，也有惊喜。',
  '走神也可能有收获\n给思绪一条散步的小路。',
  '给喜欢的事一点时间\n不用急着证明它的意义。',
  '进度可以很小\n愿意开始就已经很好。',
  '偶尔抬头看看窗外\n生活也是灵感的来源。'
];
const footerDefaults: string[] = [
  '没有紧迫的事。给好奇心一点时间。',
  '想到什么就记一点，不用马上整理。',
  '把大的想法，拆成今天的一小步。',
  '伸个懒腰，让眼睛休息一会儿。',
  '允许一个想法暂时没有答案。',
  '有些收获，会在慢下来以后出现。',
  '收藏一个细节，也是在照顾灵感。',
  '今天的随手一记，可能是明天的开始。',
  '走一会儿神，再回到喜欢的事情。',
  '不用填满每一分钟。留一点余地。'
];

export function workspaceTipItems(texts: TipTexts, id: string, locale: string): TipItem[] {
  if (id === 'daily') {
    return texts.daily.length ? texts.daily : defaultDailyTipIds.map((key: string): TipItem => {
      return { id: key, text: uiText(key, locale) };
    });
  }
  const saved = id === 'footer' ? texts.footer : texts.corner;
  const defaults = id === 'footer' ? footerDefaults : cornerDefaults;
  const lines = saved.length ? saved : defaults.map((line: string) => uiText(line, locale));
  return lines.map((line: string, index: number): TipItem => { return { id: 'tip-' + index, text: line }; });
}

export function replaceWorkspaceTips(texts: TipTexts, id: string, rows: TipItem[], caption: string): TipTexts {
  const next = normalizeTipTexts(texts);
  if (id === 'daily') { next.daily = rows; next.caption = caption; }
  else if (id === 'footer') { next.footer = rows.map((row: TipItem) => row.text); }
  else if (id === 'corner-tips') { next.corner = rows.map((row: TipItem) => row.text); }
  else { throw new Error('Unknown tip component'); }
  return normalizeTipTexts(next);
}

export function tipTextOverflow(rows: TipItem[], daily: boolean, caption: string): boolean {
  // Match normalizeTipTexts before trimming. Count the separators without
  // joining the entire draft on each edit. The closing note has its own limit.
  if (daily && caption.length > maxTipTextLength) { return true; }
  let length = Math.max(0, rows.length - 1);
  for (const row of rows) {
    length += row.text.length;
    if (length > maxTipTextLength) { return true; }
  }
  return false;
}

export function moveTipItem(rows: TipItem[], id: string, to: number): TipItem[] {
  const from = rows.findIndex((row: TipItem) => row.id === id);
  if (from < 0 || to < 0 || to >= rows.length || to === from) { return rows; }
  const next = rows.slice();
  next.splice(to, 0, next.splice(from, 1)[0]);
  return next;
}

export function moveTipRelative(rows: TipItem[], source: string, target: string, after: boolean): TipItem[] {
  if (source === target || typeof after !== 'boolean') { return rows; }
  const positions = new Map<string, number>();
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (!row || typeof row.id !== 'string' || !row.id.trim() || positions.has(row.id)) { return rows; }
    positions.set(row.id, i);
  }
  const from = positions.get(source), to = positions.get(target);
  if (from === undefined || to === undefined) { return rows; }
  // Removing the source shifts a later target one slot to the left.
  return moveTipItem(rows, source, to - (from < to ? 1 : 0) + (after ? 1 : 0));
}

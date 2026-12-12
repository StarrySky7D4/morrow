import { TextureSelection } from './TextureSource';

export class MaterialChoice {
  id: string = '';
  enabled: boolean = false;
  mode: string = '跟随主题';
  blur: number = 22;
  opacity: number = 76;
  radius: number = 20;
  inheritRadius: boolean = true;
  color: string = '';
  follow: string = '';
  depth: number = -1;
}

export const materialModes: string[] = ['跟随主题', '磨砂', '超透', '液体玻璃'];

export interface MaterialPreset {
  blur: number;
  opacity: number;
}

export function materialPreset(mode: string, frostedOpacity: number): MaterialPreset {
  switch (mode) {
    case '超透': return { blur: 1, opacity: 10 };
    case '液体玻璃': return { blur: 6, opacity: 18 };
    default: return { blur: 22, opacity: frostedOpacity };
  }
}

export interface TipItem { id: string; text: string; }

export class TipTexts {
  corner: string[] = [];
  footer: string[] = [];
  daily: TipItem[] = [];
  caption: string = '';
}

export const tipComponentIds: string[] = ['corner-tips', 'footer', 'daily'];
export const defaultDailyTipIds: string[] = ['给自己倒一杯水', '把一个想法写下来', '留十分钟，随便探索'];
export const maxTipItems: number = 100;
export const maxTipTextLength: number = 16000;

function dailyTipId(id: string): boolean {
  return defaultDailyTipIds.includes(id) || /^daily:[a-f0-9]{32}$/.test(id);
}

function normalizeTipLines(lines: string[]): string[] {
  if (!Array.isArray(lines) || lines.length > maxTipItems ||
    lines.some((line: string) => typeof line !== 'string' || line.length > maxTipTextLength) ||
    lines.join('\n').length > maxTipTextLength) { throw new Error('Invalid tip text'); }
  return lines.map((line: string) => line.trim()).filter((line: string) => line.length > 0);
}

export function normalizeTipTexts(value: TipTexts): TipTexts {
  if (!value || !Array.isArray(value.daily) || value.daily.length > maxTipItems ||
    typeof value.caption !== 'string' || value.caption.length > maxTipTextLength || /[\r\n]/.test(value.caption)) {
    throw new Error('Invalid tip settings');
  }
  const next = new TipTexts();
  next.corner = normalizeTipLines(value.corner); next.footer = normalizeTipLines(value.footer); next.caption = value.caption.trim();
  const ids = new Set<string>();
  for (const row of value.daily) {
    if (!row || typeof row.id !== 'string' || !dailyTipId(row.id) || ids.has(row.id) ||
      typeof row.text !== 'string' || /[\r\n]/.test(row.text)) { throw new Error('Invalid daily tip'); }
    ids.add(row.id);
  }
  normalizeTipLines(value.daily.map((row: TipItem) => row.text));
  next.daily = value.daily.map((row: TipItem): TipItem => { return { id: row.id, text: row.text.trim() }; })
    .filter((row: TipItem) => row.text.length > 0);
  return next;
}

export function tipCompletion(daily: string[], active: string[]): string[] {
  return daily.filter((id: string) => !dailyTipId(id) || active.includes(id));
}

export class AppearanceSnapshot {
  theme: string = '白色';
  mode: string = '磨砂';
  opacity: number = 76;
  radius: number = 20;
  accent: string = '';
  grayscale: number = 0;
  lightness: number = 88.5;
  background: string = '默认';
  // An explicit solid color takes precedence. Tint 0 follows the theme.
  solid: string = '';
  solidTint: number = 0;
  canvasLiquid: boolean = false;
  canvasBlur: number = 0;
  canvasOpacity: number = 0;
  canvasColor: string = '';
  texture: TextureSelection | null = null;
  mediaPlaying: boolean = true;
  font: string = '';
  locale: string = 'zh';
  followSystemLanguage: boolean = false;
  codexFace: boolean = false;
  daily: string[] = [];
  materials: MaterialChoice[] = [];
  tipTexts: TipTexts = new TipTexts();
  visualStyle: string = 'flat';
  styleDepth: number = 1;
  sidebarExpanded: boolean = true;
  appearanceExpanded: boolean = true;
}
export const visualStyles: string[] = ['flat', 'neumorphism', 'paper', 'clay', 'fluent', 'brutalist', 'industrial'];
export const visualStyleLabels: string[] = ['扁平 · 默认', 'Neumorphism · 新拟态', '纸感', '黏土', 'Fluent 流畅', '粗野主义', '工业风'];
// The first four IDs match persisted Flutter component IDs.
const summaryMaterials: Record<string, string> = {
  '灵感': 'summary:灵感收件箱',
  '进行中': 'summary:小项目',
  '实验': 'summary:实验室',
  '收藏': 'summary:已收藏',
  '回收站': 'summary:回收站'
};
export const summaryMaterialIds: string[] = Object.values(summaryMaterials);
export function summaryMaterialId(section: string): string {
  return summaryMaterials[section] ?? '';
}
export function styleRadiusScale(style: string): number {
  return [1, 1, .24, 1.3, .55, .18, .4][visualStyles.indexOf(style)] ?? 1;
}
function materialIndex(materials: MaterialChoice[]): Map<string, MaterialChoice> {
  const entries = new Map<string, MaterialChoice>(); for (const m of materials) { entries.set(m.id, m); }
  return entries;
}
function materialFollow(entries: Map<string, MaterialChoice>, id: string): string {
  return entries.get(id)?.follow ?? (entries.has('summary') && summaryMaterialIds.includes(id) ? 'summary' : '');
}
export function materialFollowChain(materials: MaterialChoice[], id: string): string[] {
  const entries = materialIndex(materials);
  const visited = new Set<string>([id]);
  const chain: string[] = [];
  let current = materialFollow(entries, id);
  while (current && !visited.has(current)) {
    visited.add(current);
    chain.push(current);
    current = materialFollow(entries, current);
  }
  return chain;
}
export function resolveMaterial(materials: MaterialChoice[], id: string): MaterialChoice | undefined {
  const entries = materialIndex(materials);
  const visited = new Set<string>(); let current = id; let inherited = false;
  while (current.length > 0) {
    if (visited.has(current)) {
      // A legacy preference could follow an ID that did not exist at the time.
      if (inherited) { return undefined; }
      throw new Error('Component material cycle');
    }
    visited.add(current);
    const material = entries.get(current);
    const follow = materialFollow(entries, current);
    if (!follow) { return material?.enabled ? material : undefined; }
    if (!material) { inherited = true; }
    current = follow;
  }
  return undefined;
}
function followAllowed(entries: Map<string, MaterialChoice>, known: Map<string, boolean>, target: string): boolean {
  const path = new Set<string>();
  let current = target;
  while (current && !known.has(current) && !path.has(current)) {
    path.add(current);
    current = materialFollow(entries, current);
  }
  const allowed = !current || known.get(current) === true;
  for (const id of path) { known.set(id, allowed); }
  return allowed;
}

export function canFollow(materials: MaterialChoice[], id: string, target: string): boolean {
  return followAllowed(materialIndex(materials), new Map<string, boolean>([[id, false]]), target);
}

export function blockedMaterialSources(materials: MaterialChoice[], id: string, sources: string[]): Set<string> {
  const entries = materialIndex(materials);
  const known = new Map<string, boolean>([[id, false]]);
  return new Set<string>(sources.filter((source: string): boolean => !followAllowed(entries, known, source)));
}

// Run only on validated, acyclic copies. Older HMOS could save a local 'quick'
// alongside the imported Flutter row. Prefer the row HMOS actually displayed,
// unless it already followed the other row (possibly through other components).
function migrateQuickCapture(rows: MaterialChoice[], links: Map<string, string>): MaterialChoice[] {
  const legacy = 'quick', canonical = 'quick-capture';
  if (!links.has(legacy) && !rows.some((row: MaterialChoice) => row.follow === legacy)) { return rows; }
  let keep = links.has(legacy) ? legacy : canonical;
  const other = keep === legacy ? canonical : legacy;
  let next = links.get(keep);
  while (next && next !== other) { next = links.get(next); }
  const reachesOther = next === other;
  if (reachesOther && links.has(other)) { keep = other; }
  const result: MaterialChoice[] = [];
  for (const row of rows) {
    if (row.id === legacy || row.id === canonical) {
      if (row.id !== keep) { continue; }
      row.id = canonical;
      if (reachesOther && !links.has(other)) {
        // A dangling chain previously resolved to the theme. Renaming its
        // missing endpoint would close a loop. Keep dormant custom parameters.
        row.follow = '';
        row.enabled = false;
      }
    }
    if (row.follow === legacy) { row.follow = canonical; }
    result.push(row);
  }
  return result;
}

// Accept dev.3/4 fields with explicit defaults. Reject corrupt numbers and graphs
// before any preferences are applied; disabled links also participate in cycles.
export function normalizeMaterials(input: MaterialChoice[]): MaterialChoice[] {
  if (!Array.isArray(input) || input.length > 4096) { throw new Error('Material budget'); }
  const ids = new Set<string>(); const out: MaterialChoice[] = [];
  for (const old of input) {
    const v = new MaterialChoice();
    v.id = old.id; v.enabled = old.enabled; v.mode = old.mode; v.blur = old.blur;
    v.opacity = old.opacity; v.radius = old.radius; v.color = old.color;
    v.follow = old.follow ?? ''; v.depth = old.depth ?? -1;
    v.inheritRadius = old.inheritRadius === undefined ? false : old.inheritRadius;
    if (typeof v.id !== 'string' || !v.id || v.id.length > 256 || ids.has(v.id) ||
      typeof v.enabled !== 'boolean' || !materialModes.includes(v.mode) ||
      !Number.isFinite(v.blur) || v.blur < 0 || v.blur > 40 ||
      !Number.isFinite(v.opacity) || v.opacity < 0 || v.opacity > 100 ||
      !Number.isFinite(v.radius) || v.radius < 0 || v.radius > 32 || typeof v.inheritRadius !== 'boolean' ||
      !Number.isFinite(v.depth) || (v.depth !== -1 && (v.depth < 0 || v.depth > 2)) ||
      typeof v.follow !== 'string' || v.follow.length > 256 ||
      (v.color !== '' && !/^#[0-9a-fA-F]{6}$/.test(v.color))) { throw new Error('Invalid material'); }
    ids.add(v.id); out.push(v);
  }
  const links = new Map<string, string>(); for (const m of out) { links.set(m.id, m.follow); }
  const checked = new Set<string>();
  for (const material of out) {
    const visiting = new Set<string>(); let current = material.id;
    while (current && !checked.has(current)) {
      if (visiting.has(current)) { throw new Error('Component material cycle'); }
      visiting.add(current); current = links.get(current) ?? '';
    }
    visiting.forEach((id: string) => { checked.add(id); });
  }
  return migrateQuickCapture(out, links);
}
export function mix(a: string, b: string, t: number): string {
  const aa = parseInt(a.substring(1), 16); const bb = parseInt(b.substring(1), 16);
  let result = '#';
  for (let shift = 16; shift >= 0; shift -= 8) {
    result += Math.round(((aa >> shift) & 255) * (1 - t) + ((bb >> shift) & 255) * t).toString(16).padStart(2, '0');
  }
  return result;
}
export function themeTint(color: string, themeColor: string, grayscale: number | undefined, amount: number = .08): string {
  const tint = themeColor.length > 0 ? mix(color, themeColor, amount) : color;
  if (grayscale === undefined) { return tint; }
  const n = parseInt(tint.substring(1), 16);
  const gray = Math.round(((n >> 16) & 255) * .2126 + ((n >> 8) & 255) * .7152 + (n & 255) * .0722).toString(16).padStart(2, '0');
  return mix(tint, '#' + gray + gray + gray, grayscale / 100);
}
export function alpha(color: string, value: number): string {
  return '#' + Math.round(Math.max(0, Math.min(1, value)) * 255).toString(16).padStart(2, '0') + color.substring(1);
}

export interface ReliefFrame {
  weights: number[];
  depth: number;
  darkness: number;
  surface: string;
}

export function reliefFrame(style: string, depth: number, dark: boolean, surface: string): ReliefFrame {
  return { weights: visualStyles.map((choice: string): number => choice === style ? 1 : 0),
    depth, darkness: dark ? 1 : 0, surface };
}

export function sameReliefFrame(a: ReliefFrame, b: ReliefFrame): boolean {
  return a.depth === b.depth && a.darkness === b.darkness && a.surface === b.surface &&
    a.weights.every((weight: number, index: number): boolean => weight === b.weights[index]);
}

export function blendReliefFrame(from: ReliefFrame, to: ReliefFrame, t: number): ReliefFrame {
  if (t <= 0) { return from; }
  if (t >= 1) { return to; }
  return { weights: from.weights.map((weight: number, index: number): number => weight + (to.weights[index] - weight) * t),
    depth: from.depth + (to.depth - from.depth) * t,
    darkness: from.darkness + (to.darkness - from.darkness) * t,
    surface: mix(from.surface, to.surface, t) };
}

export interface InputAppearance {
  style: string;
  depth: number;
  dark: boolean;
  radius: number;
  surface: string;
  line: string;
  accent: string;
  relief?: ReliefFrame;
  borders?: InputBorderStates;
}

export const defaultInputAppearance: InputAppearance = {
  style: 'flat', depth: 1, dark: false, radius: 13, surface: '#F8F7FC', line: '#13302D43', accent: '#7662BA'
};

export interface InputBorderPaint { width: number; color: string; }

export interface InputBorderStates {
  normal: InputBorderPaint;
  focused: InputBorderPaint;
  disabled: InputBorderPaint;
}

export function inputBorderPaint(theme: InputAppearance, focused: boolean, enabled: boolean, errorColor: string = ''): InputBorderPaint {
  const borders = theme.borders;
  if (borders) {
    const paint = !enabled ? borders.disabled : focused ? borders.focused : borders.normal;
    return enabled && errorColor ? { width: paint.width, color: errorColor } : paint;
  }
  const base = theme.style === 'brutalist' ? 2 : theme.style === 'industrial' ? 1.6 : 1;
  if (enabled) {
    return { width: base + (focused && theme.style !== 'flat' ? .5 : 0), color: errorColor || (focused ? theme.accent : theme.line) };
  }
  const opacity = theme.line.length === 9 ? parseInt(theme.line.slice(1, 3), 16) / 255 : 1;
  return { width: base, color: alpha('#' + theme.line.slice(-6), theme.style === 'neumorphism' ? .45 : opacity * .45) };
}

export function luminance(color: string): number {
  const n = parseInt(color.substring(1), 16); const channels: number[] = [];
  for (let shift = 16; shift >= 0; shift -= 8) {
    const c = ((n >> shift) & 255) / 255; channels.push(c <= .04045 ? c / 12.92 : Math.pow((c + .055) / 1.055, 2.4));
  }
  return channels[0] * .2126 + channels[1] * .7152 + channels[2] * .0722;
}
export function contrast(a: string, b: string): number {
  const x = luminance(a); const y = luminance(b); return (Math.max(x, y) + .05) / (Math.min(x, y) + .05);
}
export function onAccent(accent: string): string {
  return contrast('#FFFFFF', accent) >= contrast('#000000', accent) ? '#FFFFFF' : '#000000';
}

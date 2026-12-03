import { util } from '@kit.ArkTS';
import { CodexFormat } from './CodexResponse';

export interface CodexModelScope { reference: string; origin: string; target: string; }
export interface CodexModelChoice extends CodexModelScope { model: string; }
interface ModelListEntry { id?: string; }
interface ModelList { data?: ModelListEntry[]; }

const encoder = new util.TextEncoder();

export function validCodexModelId(value: string): boolean {
  return typeof value === 'string' && value.length > 0 && value === value.trim() &&
    !/[\x00-\x1f\x7f]/.test(value) && encoder.encodeInto(value).length <= 128;
}

export function validCodexTarget(value: string): boolean {
  return typeof value === 'string' && value.length <= 1800 &&
    /^(?:\/[A-Za-z0-9._~-]+)+$/.test(value) && !/\/\.{1,2}(?:\/|$)/.test(value);
}

export function codexModelsTarget(target: string, format: CodexFormat): string {
  const suffix = format === 'chat' ? '/chat/completions' : '/responses';
  return validCodexTarget(target) && target.endsWith(suffix) ? target.slice(0, -suffix.length) + '/models' : '';
}

export function parseCodexModelList(text: string): string[] {
  const value = JSON.parse(text) as ModelList;
  if (!value || !Array.isArray(value.data)) { throw new Error('CodexModelListUnavailable'); }
  const ids = new Set<string>();
  for (const entry of value.data) {
    if (entry?.id && validCodexModelId(entry.id)) { ids.add(entry.id); }
  }
  return Array.from(ids);
}

function sameScope(left: CodexModelScope, right: CodexModelScope): boolean {
  return left.reference === right.reference && left.origin === right.origin && left.target === right.target;
}

export function modelForScope(choices: CodexModelChoice[] | undefined, scope: CodexModelScope): string | undefined {
  return choices?.find((choice: CodexModelChoice): boolean => sameScope(choice, scope))?.model;
}

export function chooseCodexModel(choices: CodexModelChoice[] | undefined, scope: CodexModelScope, model: string): CodexModelChoice[] {
  const next = choices?.filter((choice: CodexModelChoice): boolean => !sameScope(choice, scope)) ?? [];
  next.push({ reference: scope.reference, origin: scope.origin, target: scope.target, model });
  return next;
}

export function validCodexModelChoices(choices?: CodexModelChoice[]): boolean {
  if (choices === undefined) { return true; }
  if (!Array.isArray(choices)) { return false; }
  const keys = new Set<string>();
  for (const choice of choices) {
    if (!choice || typeof choice.reference !== 'string' || !/^[a-f0-9]{64}$/.test(choice.reference) ||
      typeof choice.origin !== 'string' || !/^https?:\/\/[^\s/?#@\\]+$/.test(choice.origin) ||
      !validCodexTarget(choice.target) || !validCodexModelId(choice.model)) { return false; }
    const key = choice.reference + '\n' + choice.origin + '\n' + choice.target;
    if (keys.has(key)) { return false; }
    keys.add(key);
  }
  return true;
}

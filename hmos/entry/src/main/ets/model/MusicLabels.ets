import { uiText } from './UiStrings';

// Rust supplies these two labels for a sidecar or embedded lyrics. Other
// sources may be a user-selected filename or include an artist name.
export function musicSourceLabel(source: string, locale: string): string {
  return source === '歌词文件' || source === '音频内嵌' ? uiText(source, locale) : source;
}

export function musicErrorLabel(error: string, locale: string): string {
  const reason = error.replace(/^(Error:\s*)+/, '');
  // Leave provider messages, codes and paths untouched, including diagnostics
  // with a translated phrase embedded in a larger string.
  if (!/[\u4e00-\u9fff]/.test(reason) || uiText(reason, 'en') === reason) { return error; }
  return uiText(reason, locale);
}

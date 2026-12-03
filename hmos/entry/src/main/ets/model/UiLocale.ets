export const uiLanguageNames: Record<string, string> = {
  'zh': '简体中文', 'en': 'English', 'ja': '日本語', 'ko': '한국어', 'de': 'Deutsch',
  'fr': 'Français', 'es': 'Español', 'pt': 'Português', 'ru': 'Русский'
};

export const uiLanguages: string[] = Object.keys(uiLanguageNames);
export const uiLanguageChoices: string[] = ['system', ...uiLanguages];

export function resolveUiLocale(choice: string, systemLanguage: string): string {
  if (uiLanguages.includes(choice)) { return choice; }
  const language = systemLanguage.trim().split(/[-_]/)[0].toLowerCase();
  return uiLanguages.includes(language) ? language : 'en';
}

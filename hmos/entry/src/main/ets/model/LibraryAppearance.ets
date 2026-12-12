import { AppearanceSnapshot, MaterialChoice } from './Appearance';
import { encodeAppearancePreferences } from './AppearancePreferences';
import { uiLanguageChoices } from './UiLocale';

interface WindowsAppearance {
  theme: string;
  mode: string;
  opacity: number;
  radius: number;
  accent: string;
  grayscale: number;
  lightness: number;
  background: string;
  solid: string;
  solidTint?: number;
  canvasLiquid: boolean;
  canvasBlur: number;
  canvasOpacity: number;
  canvasColor: string;
  mediaPlaying: boolean;
  visualStyle: string;
  styleDepth: number;
  sidebarExpanded: boolean;
  appearanceExpanded: boolean;
  daily: string[];
  materials: MaterialChoice[];
}

export interface WindowsAppearanceProfile {
  version: number;
  appearance: WindowsAppearance | null;
  locale: string | null;
  font: string | null;
}

export interface SavedAppearanceSnapshot {
  raw: string;
  scoped: boolean;
}

export interface LibraryBackupAppearance {
  scope: string;
  raw: string;
}

// Use the same complete candidate and validation as a change made in settings.
export function windowsAppearanceSeed(profile: WindowsAppearanceProfile): string {
  if (profile.version !== 1 || (profile.locale !== null && !uiLanguageChoices.includes(profile.locale)) ||
    (profile.font !== null && typeof profile.font !== 'string')) {
    throw new Error('Invalid Windows appearance');
  }
  const next = new AppearanceSnapshot();
  next.followSystemLanguage = profile.locale === null || profile.locale === 'system';
  if (!next.followSystemLanguage) { next.locale = profile.locale!; }
  next.font = profile.font ?? '';
  const appearance = profile.appearance;
  if (appearance !== null) {
    next.theme = appearance.theme;
    next.mode = appearance.mode;
    next.opacity = appearance.opacity;
    next.radius = appearance.radius;
    next.accent = appearance.accent;
    next.grayscale = appearance.grayscale;
    next.lightness = appearance.lightness;
    next.background = appearance.background;
    next.solid = appearance.solid;
    if (appearance.solidTint !== undefined) { next.solidTint = appearance.solidTint; }
    next.canvasLiquid = appearance.canvasLiquid;
    next.canvasBlur = appearance.canvasBlur;
    next.canvasOpacity = appearance.canvasOpacity;
    next.canvasColor = appearance.canvasColor;
    next.mediaPlaying = appearance.mediaPlaying;
    next.visualStyle = appearance.visualStyle;
    next.styleDepth = appearance.styleDepth;
    next.sidebarExpanded = appearance.sidebarExpanded;
    next.appearanceExpanded = appearance.appearanceExpanded;
    next.daily = appearance.daily;
    next.materials = appearance.materials;
  }
  return encodeAppearancePreferences(next, undefined);
}

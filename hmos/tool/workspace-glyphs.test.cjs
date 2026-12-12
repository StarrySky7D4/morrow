'use strict';
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { test } = require('node:test');

const main = join(__dirname, '../entry/src/main');
const index = readFileSync(join(main, 'ets/pages/Index.ets'), 'utf8');
const plugins = readFileSync(join(main, 'ets/pages/PluginLibrary.ets'), 'utf8');

// Flutter test.58 fb901c5b: main.dart, pages/workspace_pages.dart, visual_style_picker.dart,
// theme_plugins/theme_plugin_tile.dart and plugins/{plugin_settings_page,plugin_library,protection_backup}.dart.
const controls = {
  icon: { folder_open_rounded: 0xf77d },
  summaryIcon: { folder_open: 0xe2a4, bookmarks_outlined: 0xeee5 },
  Navigation: { more_horiz: 0xe402 },
  Hero: { arrow_forward_rounded: 0xf57a },
  StylePicker: { style_outlined: 0xf3f6 },
  ThemePluginRow: { check_circle_outline: 0xe15a, palette_outlined: 0xf24f },
  AppearanceCanvas: { circle_outlined: 0xef53 },
  DailyPanel: { bolt_outlined: 0xeedd },
  DailyTaskMark: { circle_outlined: 0xef53, check_circle_rounded: 0xf635 },
  DetailTaskPanel: { circle_outlined: 0xef53, check_circle_rounded: 0xf635 },
  SavedTaskActions: { more_horiz: 0xe402 },
  PluginSettingsButton: { extension_outlined: 0xf03f, chevron_right: 0xe15f },
  FontSettingsLink: { font_download_outlined: 0xf096, chevron_right: 0xe15f },
  PluginSettings: { edit_note: 0xf04f6 },
  ProtectionPanel: { key_rounded: 0xf0343 },
  Settings: { arrow_back: 0xe092 },
  IoSettingsLink: { chevron_right_rounded: 0xf63b },
};

function member(name) {
  const source = name === 'IoSettingsLink' ? plugins : index;
  const method = source.match(new RegExp('^([ \\t]*)(?:private\\s+)?' + name + '\\s*\\([^\\n]*?\\)[^{]*\\{[\\s\\S]*?^\\1}', 'm'));
  assert.ok(method, `Missing ${name}`);
  return method[0].replace(/\/\/[^\n]*/g, '').replace(/\s+/g, '');
}

for (const [name, glyphs] of Object.entries(controls)) {
  test(`${name} uses the Flutter Material icons for this control`, () => {
    const body = member(name);
    for (const [icon, point] of Object.entries(glyphs)) {
      const code = '0x' + point.toString(16);
      assert.match(body, new RegExp(code + '\\b', 'i'), `${name} needs Icons.${icon} (${code})`);
    }
  });
}

test('navigation and project/favorite summaries keep their distinct icon choices', () => {
  assert.match(member('NavigationItem'), /this\.icon\(section\)/);
  assert.match(member('icon'), /'进行中'\?0xf77d\b/i);
  assert.match(member('PageIntro'), /this\.summaryIcon\(this\.section\)/);
  const summary = member('summaryIcon');
  assert.match(summary, /'进行中'\?0xe2a4\b/i);
  assert.match(summary, /'收藏'\?0xeee5\b/i);
});

test('the active theme gets the check, other themes get the palette', () => {
  assert.match(member('ThemePluginRow'), /active===entry\.id\?0xe15a:0xf24f\b/i);
});

test('the registered Material font maps every workspace icon to a real glyph, including supplementary characters', () => {
  assert.match(index, /familyName:\s*'MorrowIcons'\s*,\s*familySrc:\s*\$rawfile\('materialicons\.otf'\)/);
  const font = readFileSync(join(main, 'resources/rawfile/materialicons.otf'));
  function table(name) {
    for (let i = 0; i < font.readUInt16BE(4); i++) {
      const offset = 12 + 16 * i;
      if (font.toString('ascii', offset, offset + 4) === name) return font.readUInt32BE(offset + 8);
    }
    assert.fail(`Missing font table ${name}`);
  }
  const count = font.readUInt16BE(table('maxp') + 4);
  const cmap = table('cmap');
  // Format 12 includes both BMP and non-BMP code points, e.g. edit_note (U+F04F6).
  const groups = [];
  for (let i = 0; i < font.readUInt16BE(cmap + 2); i++) {
    const sub = cmap + font.readUInt32BE(cmap + 8 + i * 8);
    if (font.readUInt16BE(sub) !== 12) continue;
    for (let j = 0; j < font.readUInt32BE(sub + 12); j++) {
      const at = sub + 16 + j * 12;
      groups.push({ start: font.readUInt32BE(at), end: font.readUInt32BE(at + 4), glyph: font.readUInt32BE(at + 8) });
    }
    break;
  }
  for (const [icon, point] of Object.entries(Object.assign({}, ...Object.values(controls)))) {
    const range = groups.find(g => point >= g.start && point <= g.end);
    const id = range && range.glyph + point - range.start;
    assert.ok(id > 0 && id < count, `Missing glyph for Icons.${icon} (U+${point.toString(16)})`);
  }
});

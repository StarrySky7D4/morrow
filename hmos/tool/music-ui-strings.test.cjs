'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT_PATH || process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { actualStrings, locales, uiPath } = require('./task-decision-i18n.cjs');
const { messages, uiText } = actualStrings();
const model = path.dirname(uiPath);

function labels() {
  const filename = path.join(model, 'MusicLabels.ets');
  const { outputText, diagnostics } = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    fileName: filename, reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
  });
  assert.deepEqual(diagnostics, []);
  const output = {};
  vm.runInNewContext(outputText, {
    exports: output,
    require(name) { assert.equal(name, './UiStrings'); return { uiText }; },
  }, { filename });
  return output;
}

// Check the generator without writing the catalog or requiring the Flutter worktree.
function regenerated() {
  const filename = path.join(__dirname, 'generate-ui-strings.cjs');
  let content;
  const memory = {
    readFileSync: () => '{}',
    writeFileSync(file, value) { assert.equal(file, uiPath); content = value; },
  };
  const context = {
    __dirname, process: { argv: [], env: {} },
    require: id => id === 'node:fs' ? memory : require(id),
  };
  vm.runInNewContext(fs.readFileSync(filename, 'utf8') + '\nthis.keys = Object.keys(musicControls);', context);
  return {
    keys: context.keys,
    messages: JSON.parse(content.slice(content.indexOf('= {') + 2, content.lastIndexOf('};') + 1)),
  };
}

const { musicSourceLabel, musicErrorLabel } = labels();
const generated = regenerated();
const actions = new Set([
  '随身听', '上移歌曲', '下移歌曲', '拖拽排序', '播放进度', '更换歌曲封面', '底部显示提示语', '底部显示歌词',
  '正在匹配歌词…', '重试匹配歌词', '正在读取歌词…', '存在多个版本，请在搜索中选择', '未找到歌词，可导入或重新搜索',
  '无法连接歌词服务，请稍后重试或导入本地歌词。', '无时间轴', '暂无歌词', '尚未读取到歌词', '歌词文件', '音频内嵌',
  '歌曲无法播放，请检查文件或更换音频格式。',
]);
// Include the actual panel, playlist, footer and lyrics viewer literals, including recovery controls.
for (const name of ['MusicPanel', 'MusicFooter', 'MusicLyricsSearchDialog']) {
  const source = fs.readFileSync(path.join(model, '..', 'pages', name + '.ets'), 'utf8');
  for (const [, key] of source.matchAll(/'([^'\n]*[\u4e00-\u9fff][^'\n]*)'/g)) actions.add(key);
}
for (const locale of locales) {
  test('music panel, menu, lyrics and recovery language in ' + locale, () => {
    const t = key => uiText(key, locale);
    for (const key of new Set([...actions, ...generated.keys])) {
      if (locale === 'zh') { assert.equal(t(key), key); continue; }
      assert.ok(messages[locale][key]?.trim(), key);
      if (locale !== 'ja') assert.doesNotMatch(t(key), /[\u4e00-\u9fff]/, key);
      if (generated.keys.includes(key)) assert.equal(generated.messages[locale][key], t(key), key);
    }
    for (const [first, second] of [['上移歌曲', '下移歌曲'], ['播放音乐', '暂停音乐'], ['底部显示提示语', '底部显示歌词'],
      ['正在匹配歌词…', '重试匹配歌词'], ['存在多个版本，请在搜索中选择', '未找到歌词，可导入或重新搜索']]) {
      assert.notEqual(t(first), t(second));
    }
    for (const source of ['歌词文件', '音频内嵌']) assert.equal(musicSourceLabel(source, locale), t(source));
    // Filenames, artist names and unrelated message keys are data, even when a substring matches a UI label.
    for (const source of ['', '歌词文件.lrc', 'LRCLIB', 'LRCLIB · 音频内嵌', '歌手（可选）', '搜索歌词', 'constructor']) {
      assert.equal(musicSourceLabel(source, locale), source);
    }
    for (const reason of ['音频超出当前导入额度，请选择较小的文件。', '歌词所属曲目已变化，未保存。', '歌曲无法播放，请检查文件或更换音频格式。']) {
      assert.equal(musicErrorLabel('Error: Error: ' + reason, locale), t(reason));
      assert.equal(musicErrorLabel(reason, locale), t(reason));
    }
    for (const diagnostic of ['Error: constructor', 'Error: MusicSourceMismatch', 'Error: 歌词所属曲目已变化，未保存。 [unknown]']) {
      assert.equal(musicErrorLabel(diagnostic, locale), diagnostic);
    }
  });
}

test('English menu terminology matches the Windows track menu', () => {
  assert.equal(uiText('上移歌曲', 'en'), 'Move track up');
  assert.equal(uiText('下移歌曲', 'en'), 'Move track down');
  assert.equal(uiText('播放进度', 'en'), 'Playback position');
  assert.equal(musicSourceLabel('音频内嵌', 'en'), 'Embedded in audio');
});

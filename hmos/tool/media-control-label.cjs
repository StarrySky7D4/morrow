'use strict';

// The device probes use Chinese labels. API 26 can omit accessibilityText on
// custom buttons and report only the child Material icon as originalText.
const actions = new Map([
  ['播放', '播放'], ['Play', '播放'], ['▷', '播放'], ['\ue4cb', '播放'],
  ['暂停', '暂停'], ['Pause', '暂停'], ['Ⅱ', '暂停'], ['\ue47c', '暂停'],
  ['全屏', '全屏'], ['Fullscreen', '全屏'], ['\ue2cb', '全屏'],
  ['退出全屏', '退出全屏'], ['Exit fullscreen', '退出全屏'], ['\ue2cc', '退出全屏']
]);

function mediaControlLabel(button) {
  const values = new Set();
  for (const node of [button, ...(button?.children || [])]) {
    const data = node?.attributes || node;
    for (const text of [data?.accessibilityText, data?.originalText, data?.text]) {
      if (actions.has(text)) values.add(actions.get(text));
    }
  }
  if (values.size > 1) throw new Error('Conflicting media control labels');
  return values.values().next().value;
}

module.exports = { mediaControlLabel };

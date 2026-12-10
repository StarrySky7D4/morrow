# v191 / dev181 歌词复制与搜索焦点

2026-12-10 · `0.1.0-hmos-dev.181` · `1000181` · `codex/ArkTsUI` · 基线 `412e3553`

## 实现

歌词正文对照 Flutter 的 `SelectableText`，启用 ArkUI 原生选择、触摸获取焦点和本机剪贴板。`Ctrl+A` 可以选中滚动区域之外的歌词，`Ctrl+C` 复制完整选区。正文沿用现有歌词文件、内嵌、在线结果和未保存候选的读取流程。[Flutter 歌词正文](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/music/music_panel.dart#L195-L229) · [ArkUI Text](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-basic-components-text/)

搜索弹窗的歌名和歌手输入框复用主题输入框装饰。焦点边线随 Tab 移动，点击输入框可呼出软键盘。提交时清除焦点并交回现有歌词查询流程。[Flutter 歌词搜索](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/music/lyrics_dialog.dart)

## 模拟器复查

在 1320 × 2232 与 3184 × 2232 的 API 26 x86_64 模拟器上用独立探针验证原生选区。旧属性组合无法通过点击获得文本焦点和执行键盘全选。使用新版属性，在两个屏幕上均能以键盘选中全部 64 行。复制回调逐字符匹配 2,101 个 UTF-16 代码单元的原文，包含时间戳、换行、汉字、emoji 和组合字符。

两个模拟器的隔离整包均导入了测试音频与 64 行 LRC，窄屏使用目录导入，宽屏使用配对导入。歌词读回全文，实测全选复制后可粘贴到歌名搜索框。Tab 移动到歌手输入框后，可以用物理键输入并取消返回播放列表。两种尺寸的截图均确认，当前输入框的边线显示主题色，焦点移开后恢复。

## 构建与回归

1,631 项 ArkTS 模型和工具测试通过。标准包和隔离包分别完整执行 34 个 API 26 构建任务。172 项应用输入与 410 项原生输入对照 Git 索引核验，复用 v190 的 ARM64 与 x86_64 Rust 静态库。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准包 | 73,511,793 | `4d1479fa565268911e48fcfa280d304f06e709e3d24d8fc9c8adb13894dd0f31` |
| x86_64 隔离测试包 | 44,148,907 | `2c133fde34cf9ea6ce110640d7109d459d4eb73f5157294286995296f581b8e9` |

ARM64 真机和在线歌词服务待验证。模拟器采样、构建与输入核验记录位于 `hmos/.build/v191-lyrics-workflow/`。

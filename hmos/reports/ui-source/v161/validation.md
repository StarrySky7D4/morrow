# v161 / dev151 Markdown 链接与代码阅读

2026-12-04 · `0.1.0-hmos-dev.151` · `1000151` · `codex/ArkTsUI`

## Windows 参照与实现

- 对照 Flutter `IdeaMarkdown` 和锁定的 `flutter_markdown_plus` 1.0.12 与 Dart `markdown` 7.3.1。使用该 Dart 版本验证正文和表格裸网址、邮箱、括号、粗体和行内代码的渲染结果。鸿蒙复用原 Rust Markdown 投影和链接校验，把有效的 HTTP(S)、`www` 和邮箱地址作为原生可点击文字。显式链接、图片、代码和正文标点仍按各自语义显示。[Flutter 阅读实现](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/content/idea_markdown.dart#L21-L60) · [锁定版本](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/pubspec.lock#L291-L298) · [GFM 自动链接](https://github.github.com/gfm/#autolinks-extension-)
- 代码块按内容宽度显示，并在阅读栏内横向滚动。沿用正文原生选区，复制时保留实际换行和缩进。链接元数据超出渲染预算时保留原正文。[ArkUI Scroll](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-container-scroll/)
- 邮箱链接使用鸿蒙的 `sendToData` 动作将 `mailto` URI 交给邮件应用。[鸿蒙邮件应用接口](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/start-email-apps-by-mailto/)

## 模拟器对照

- v160 隔离包的测试网址显示为普通文字，窄屏和宽屏的代码区均使用随面板宽度换行的文字控件。两台 API 26 x86_64 模拟器覆盖安装 v161 后，原卡片和原草稿分别保持可读。横向拖动后，两端截图均显示代码右端的 `RIGHT_MARKER`，下方正文位置保持一致。
- 窄屏从正文全选并系统复制，在新建编辑器读回全部 233 个字符的代码长行、下一行的两个缩进空格和代码之后的段落。宽屏重启后重新打开原草稿，切换双栏预览再回到正文，读回同一份 567 字节的 Markdown 源文。
- 正文的 HTTP(S)、`www`、邮箱以及表格中的网址显示下划线。点按窄屏表格中的测试网址后，系统切换至鸿蒙浏览器。点按测试邮箱后，系统显示「暂无可用打开方式」。行内代码里的网址仍按代码样式显示。
- 首次自动复测的选择菜单类型与平台实际节点不符，宽屏脚本也先滚动了外层编辑器。改用原生选择菜单和实际预览滚动区后完成对应复测。

仍待验证已安装邮件客户端的收件人交接、实体设备及正式签名。

## 构建

- Rust 宿主 264 项通过，23 项忽略。ArkTS 模型和工具 1,586 项通过。标准包含 ARM64 和 x86_64，这两种架构均重新构建 Rust 静态库。标准和隔离包各核对 166 项源码与构建输入。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,838,266 | `b358c91e198fc12c2a4eb6d89d8e3324ad93d0cc768f6a3d5026e83438108a01` |
| x86_64 隔离测试 HAP | 43,610,489 | `09332a7a76fbd4396405e93d4ccfe2e1f5fe04f1fcf1eaefbf07e2d265f873c6` |

# v202 / dev192 文档首尾选区接续

2026-12-10 · `0.1.0-hmos-dev.192` · `1000192` · `codex/ArkTsUI` · 基线 `a3f1f5d1`

## Windows 对照

Windows test.58 的小键盘首尾快捷键使用 Flutter `EditableText` 的选择操作。按住 Shift 后续移动时，选区锚点保留，活动端可以收缩到锚点并越过它。使用原快捷键源码和本机 Flutter Material 控件运行 Windows 平台变体，核对了横向、纵向、行尾、按词移动、组合字符和连写字素。[Windows 快捷键源码](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/windows_editor_shortcuts.dart)

## 鸿蒙实现

卡片标题、正文、实验假设和结论，以及新卡待办行，在 `Ctrl+Shift+Home/End` 或关闭 Num Lock 的等效小键盘选择后保留活动端。横向按字素移动复用 Rust `unicode-segmentation` 的 Unicode 16 规则，按词移动使用 NDK ICU 词边界，并按 Flutter 的规则跳过标点和空格、保留硬换行处的停顿。

纵向和行首尾选择由 ArkUI 处理实际按键。需要修正活动端时，控件从该端处理键盘事件，再围绕原锚点恢复选区。临时范围在控件内消化，草稿接收最终范围。输入法组合期间继续交由平台处理。[ArkUI 按键派发接口](https://developer.huawei.com/consumer/cn/doc/harmonyOS-references/arkts-apis-uicontext-uicontext/)

## 模拟器回归

宽屏 API 26 x86_64 基线 dev191 在 `first line\nsecond line` 的偏移 16 选到文首后，按 Shift+右再输入 `x` 得到 `x line`。最终包从活动端收缩选区，得到 `fxd line`。首个候选在原生处理组合字符和按词选择时仍有偏差，最终包改用上述边界规则。

- 1320 × 2232 和 3184 × 2232 的最终包各通过 20 组正文操作，覆盖跨越锚点、原地收起选区、上下移动、行尾、小键盘、按词及完整字素替换。
- 窄屏新卡待办行从 `abcdef` 的偏移 3 选到文首，再用 Shift+右收缩后输入 `x`，得到 `axdef`。控件保持焦点，系统输入法保持打开。宽屏待办运行遇到系统输入法首次使用的隐私确认，退出提示后测试停在重新聚焦待办行的步骤。
- 对照宽屏 dev191 与最终包的正文截图，聚焦时两份包均有同位置的紫色直角焦点框。基线在 Tab 离开正文后取消该框。正文的焦点样式仍待对齐 Flutter。

## 构建

1,648 项 ArkTS 模型及工具测试通过。9 项相关 Rust 字段测试通过，另有 1 项默认忽略。Windows 平台变体的 Flutter 选择操作测试通过。

标准包包含 ARM64 和 x86_64，隔离验证包包含 x86_64。两种架构的 Rust 静态库均重新构建。核对两份 HAP 的 174 项应用输入、对应静态库，以及 Git 索引中的 410 项原生输入。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准包 | 73,621,173 | `9e5ec16d6007abf38514e61c83e2ad92428d57ece4fc570f3acef6d7145716d4` |
| x86_64 隔离测试包 | 44,247,995 | `42f0bab84ebf1863db3dd6cf66427b9720c62009d304f766e5254250ba76b39e` |

布局、截图和测试日志位于 `hmos/.build/v202-editor-selection/`。ARM64 真机与正式签名验证待完成。

为完成窄屏安装，移除了模拟器上的 63 份临时截图及布局副本，共 134,326,534 字节。每份文件均有 SHA-256 相同的本机副本，清单保存在同一日志目录的 `narrow-archived-scratch.jsonl`。

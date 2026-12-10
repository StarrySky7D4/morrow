# v185 / dev175 编辑器文档首尾选择

2026-12-10 · `0.1.0-hmos-dev.175` · `1000175` · `codex/ArkTsUI` · 基线 `56f03364`

## Flutter 对照

Windows test.58 在 Num Lock 关闭时把小键盘 7 和 1 映射为 Home 和 End。Ctrl 和 Shift 同时按下时，Flutter 保留选区锚点，将选区活动端移到文档开头或结尾。[Windows 快捷键源码](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/windows_editor_shortcuts.dart) · [原测试](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/test/windows_editor_shortcuts_test.dart)

本机 Flutter 的 Dart 3.12 无法加载分支所用的 `material_ui`。在隔离测试中换用 Flutter SDK 的 Material 控件，保留原快捷键源码和测试断言，两个 Windows 平台变体测试均通过。

## 鸿蒙实现

- 卡片标题、正文、实验假设及结论共用的 RichEditor，以及新卡待办行的 TextArea，处理 `Ctrl+Shift+Home/End`。Num Lock 明确关闭时，小键盘 7 和 1 执行同样的选择。
- 连续切换到首尾时保留相同锚点。替换输入、选区同步和草稿存储继续经过原生控件与现有 Rust 事务。组合输入期间交由系统处理。

## 模拟器复查

- API 26 x86_64 窄屏 1320 × 2232 上，v184 的正文在按 `Ctrl+Shift+Home` 后直接输入，会把字符插到文档开头。在 v185 的首个候选上，两种屏幕各通过 18 组正文操作，包含普通移动、文档首尾选择、反向切换和回到原锚点。
- 最终隔离包在两种屏幕各复查 6 组正文操作。Home/End 及小键盘首尾选择后正确替换，连续切换后保留锚点，也可回到原锚点后继续输入。
- 窄屏的新卡待办行从 `abcdef` 的第 3 个字符后选到开头，输入后得到 `xdef`。操作前后软键盘均已显示，文本框保持焦点。
- 测试候选中，已保存卡片待办添加框的程序化选区曾唤出系统输入法授权弹窗。最终包使用原生键盘处理，宽屏复查时光标移到开头，输入框保持焦点，软键盘保持收起。

## 构建与范围

ArkTS 模型与工具测试 1,621 项通过。标准调试 HAP 包含 ARM64 和 x86_64，隔离测试包使用独立应用标识和 x86_64。核对两份 HAP 的 169 项项目输入和复用 Rust 静态库对应的 410 项原生输入。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准包 | 73,361,129 | `aa6d4b9f60744f6a7ec857c92a4d7e646635be89717b8121f35a693eb65f2a5a` |
| x86_64 隔离测试包 | 43,998,239 | `15f7401c15b95377d0889dc3266893027d9428b19b9e49dbc30642b2dcfa32ec` |

ArkUI 公开接口保存有序选区。通过快捷键选到文档开头后，普通 Shift 加方向键可能从选区另一端扩展。Num Lock 开启和状态缺失通过单元测试覆盖，模拟器仅收到关闭状态。ARM64 真机与正式签名待验证。日志保存在 `hmos/.build/v185-editor-keypad/`。

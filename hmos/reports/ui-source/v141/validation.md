# v141 / dev131 草稿标题的光标与选区

2026-12-04 · `0.1.0-hmos-dev.131` · `1000131` · `codex/ArkTsUI`

## 实现

- 标题使用 ArkUI `RichEditor` 的单行模式回放光标与选区。继续由编辑器视图校验输入归属，标题文字、UTF-16 偏移和预编辑内容写入原有 Rust 草稿记录。点击新建、`Ctrl+N` 和首次编辑卡片会自动聚焦标题，恢复草稿后等用户进入标题字段才回放选区。[Flutter 编辑器标题](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6402-L6423) · [ArkUI 选区实现](https://github.com/openharmony/arkui_ace_engine/blob/OpenHarmony-6.0-Release/frameworks/core/components_ng/pattern/rich_editor/rich_editor_pattern.cpp#L9112)
- 诊断包观察到，原标题控件会在获焦后异步全选，覆盖刚恢复的范围。延迟回放在窄屏正确替换局部选区，宽屏的范围设置仍触发系统输入法确认页。单行编辑探针在两个模拟器上都完成了局部替换。[旧控件选区实现](https://github.com/openharmony/arkui_ace_engine/blob/OpenHarmony-6.0-Release/frameworks/core/components_ng/pattern/text_field/text_field_pattern.cpp)

## 验证

- API 26 x86_64 窄屏 5555 和宽屏 5557 均从草稿列表恢复标题，按 Tab 获焦后用实体键盘替换原来的选区。已验证 `wxyz` 的选区替换为 `wxd`、中间光标插入得到 `wxdyz`，以及跨 emoji 和组合重音的选区替换得到 `前d后缀`。每种修改均在关闭编辑器并重启后读回。
- 两台模拟器完成点击新建、`Ctrl+N`、保存新卡片及从详情首次编辑的验证。窄屏另验证全选替换后使用 `Ctrl+Z` 还原标题，并检查了编辑器的单行标题布局。
- 1,547 项 ArkTS 模型与工具测试通过。新增回归覆盖预编辑范围、组合文字上屏、外部标题更新与已卸载输入框的回调。
- 标准包与隔离包均完成 API 26 构建，核对了 164 个构建输入。标准包包含 ARM64 与 x86_64，两套 Rust 静态库与 v140 逐字节一致。隔离包只包含模拟器所需的 x86_64，在同一调试应用下使用独立测试库。首轮设备包遇到旧测试库的草稿容量限制，复测保留了旧库并使用新的合成草稿。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,637,559 | `31c5588c272b4c501f3051d2d42e9a2e8ef6d45a0ca3548f9cee6ec5e99e8b16` |
| x86_64 隔离测试 HAP | 43,400,033 | `2b7c20284914d3b217cde2da39ad25b890cddcca4a7a268d6506ffc2639db628` |

真实软键盘的组合输入、ARM64 真机与正式签名待验证。

# v150 / dev140 多行草稿选区恢复

2026-12-04 · `0.1.0-hmos-dev.140` · `1000140` · `codex/ArkTsUI`

## 实现

- Flutter 装载草稿时会恢复各字段的编辑值和选区。鸿蒙此前在多行原生输入框获得焦点后设置选区，该控件会再请求输入法。窄屏用旧版隔离包复现了跨行选区变为整段替换，宽屏的系统输入界面打断了键盘导航。[Flutter 草稿恢复](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L5556-L5564) · [ArkUI 选区与输入法](https://github.com/openharmony/arkui_ace_engine/blob/OpenHarmony-6.0-Release/frameworks/core/components_ng/pattern/text_field/text_field_pattern.cpp#L6511-L6558)
- 正文、实验假设和观察使用与标题共用的 ArkUI 编辑组件，在用户进入字段时回放现有草稿中的 UTF-16 范围。正文的 TSV 转换和原件保留继续走原有事务。选区预览与输入事件仍由当前编辑器校验归属。
- 粘贴时，原生选区菜单关闭可能发出折叠光标回调。诊断中回调为 `10:10`，控制器仍持有 `7:10`，草稿的立即更新使表格粘贴被拒。现仅在原生粘贴待处理且控制器确认仍有选区时忽略这条回调。[ArkUI 粘贴处理](https://github.com/openharmony/arkui_ace_engine/blob/OpenHarmony-6.0-Release/frameworks/core/components_ng/pattern/rich_editor/rich_editor_pattern.cpp#L8790-L8837)

## 模拟器验证

- API 26 x86_64 窄屏 5555 和宽屏 5557 从隔离草稿列表恢复跨行正文。模拟器键盘的首个字符只替换含 emoji 和组合重音的选区，进程重启后读回完整修改。
- 两台模拟器分别在实验假设的中间光标处插入字符，并替换实验观察中的跨行选区。重启后通过 Tab 将字段滚入视野，读回修改后的完整文字。
- 窄屏打开仅预览布局，宽屏打开并排预览。关闭预览并回到正文，首个字符仍只替换已保存选区，重启后读回结果。
- 两台模拟器均用 `Ctrl+V` 将合成 TSV 粘贴到空白正文和恢复后的选区。两条路径都得到预期的 Markdown。替换选区时首尾文字保留，进程重启后仍能读回表格与 `clipboard-record-1.tsv` 附件。

## 构建

- 1,562 项 ArkTS 模型及工具测试通过，包含多行编辑事件、原生表格粘贴、选区守卫与编辑器归属检查。
- API 26 标准包和 x86_64 隔离包均通过构建，核对 165 项源码与配置输入。标准包包含 ARM64 和 x86_64，打包所用 Rust 静态库与 v149 哈希一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,741,848 | `f66df5119251079b0d2fb3fe4b931cab7237515adc09d585733d01dcca90d91a` |
| x86_64 隔离测试 HAP | 43,505,861 | `e8ac10b83f7d46a44218f0ca07ef5c13b266d434d7ac8cb9fce1a4a941395061` |

实机输入法组合态、ARM64 真机和正式签名待验证。

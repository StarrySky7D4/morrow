# v140 / dev130 弹窗键盘焦点

2026-12-04 · `0.1.0-hmos-dev.130` · `1000130` · `codex/ArkTsUI`

## 实现

- 以渲染顺序确定最上层弹窗。弹窗打开时，工作台、设置和被覆盖的弹窗退出键盘走焦。Esc 与系统返回键按照同一层级处理，顶层关闭后把键盘控制交回下层。[Flutter 弹窗路由](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/appearance.dart#L843-L871) · [ArkUI 焦点属性](https://developer.huawei.com/consumer/en/doc/doccenter-references/api/ts-universal-attributes-focus/)
- 卡片详情的待办输入框支持实体键盘 Tab 走焦。点击输入框仍可打开软键盘。

## 验证

- v139 在 API 26 x86_64 窄屏 5555 与宽屏 5557 上复现了草稿列表中的 Tab 越界。窄屏焦点落到工作台搜索框，宽屏落到侧栏。
- v140 最终隔离包在两台模拟器上验证卡片详情、草稿列表、嵌套的附件导入核对弹窗。正反向 Tab 均留在当前弹窗。Esc 从核对弹窗回到草稿列表，再回到工作台。草稿列表打开时按 `Ctrl+N` 不触发新建，关闭后 `Ctrl+N` 可以新建并聚焦标题。窄屏另验证 Esc 可关闭 Codex 弹层。
- 1,545 项 ArkTS 模型与工具测试通过。新增用例覆盖窄屏 Codex 的 Esc、叠层退出和工作台快捷键恢复。
- 标准包与隔离包均完成 API 26 构建。核对 163 个构建输入，隔离包沿用独立调试应用标识与合成卡片。ARM64 与 x86_64 的 Rust 静态库与 v139 逐字节一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,607,539 | `103a6b5dde11b6469d7119a3fd0e6819a047c7efbb2522e65403ef68cc45ffab` |
| 隔离测试 HAP | 72,609,506 | `e2bccf309121ef93a1385125ca12d83b94fdb75e44c2382020ed84668ba9bd56` |

## 尚待验证

- 草稿重开可读回标题，Tab 可进入标题输入框。诊断包读到 `xyz` 保存的选区 `[1,3]`，调用回放后原生控件回报 `[0,3]`，宽屏出现系统输入法确认页。两台模拟器的替换测试也观测到整段标题被替换。标题光标与选区还原待修复。[ArkUI 原生选区实现](https://github.com/openharmony/arkui_ace_engine/blob/OpenHarmony-6.0-Release/frameworks/core/components_ng/pattern/text_field/text_field_pattern.cpp)
- ARM64 真机与正式签名待验证。

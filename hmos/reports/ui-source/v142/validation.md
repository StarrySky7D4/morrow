# v142 / dev132 分类与项目阶段

2026-12-04 · `0.1.0-hmos-dev.132` · `1000132` · `codex/ArkTsUI`

## 实现

- 卡片详情和新建编辑器的「放在哪里」使用全宽 ArkUI 下拉框，标签浮在主题描边的缺口处，箭头使用应用图标字体。详情切换分类沿用 Rust 的分类和默认阶段规则，新建编辑器沿用草稿分类和阶段规则。[Flutter 详情](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L5036-L5090) · [Flutter 编辑器](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6471-L6505) · [Flutter 描边](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/style_input_border.dart#L105-L132)
- 普通卡片的阶段在待办区选择。「仅修改阶段」与「全部勾选并设置阶段」按单列排列，各自沿用原有 Rust 操作。旧版卡片仍可在详情直接提交阶段。[Flutter 任务面板](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/versioned_task_panel.dart#L546-L600)

## 构建与测试

- 1,547 项 ArkTS 模型与工具测试通过。编辑器集成测试检查分类控件的可用条件和选择后的草稿更新。
- 标准包和隔离包均完成 API 26 构建，核对 165 个构建输入。标准包包含 ARM64 与 x86_64，两套 Rust 静态库与 v141 逐字节一致。隔离包使用原调试应用标识、x86_64 和独立合成资料库。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,670,190 | `fcde66eb0eeceef77924a73979f7b62f657477ba67ba9d3134eb1d052801425f` |
| x86_64 隔离测试 HAP | 43,431,975 | `387c9922a0492aabef1ab0b5078012bfd255fdcbdb893f9de422d1aa4f8c84a5` |

## 模拟器验证

- API 26 x86_64 窄屏 5555 和宽屏 5557 实际渲染分类及阶段字段。截图检查了浮动标签缺口、主题圆角线、下拉箭头及菜单和触发区的宽度。
- 两台模拟器都把已有卡片从小项目移到实验室，重启后读回「待验证」。选择「验证中」后直接关闭，重启仍显示「待验证」。单独保存阶段后读回「验证中」，批量勾选后再次重启读回「已记录」和已完成待办。
- 两台模拟器都在新建编辑器中选择小项目，保存并重启后从详情读回「小项目」和新建卡片的默认阶段「推进中」。
- 从详情的原生分类菜单按 Esc，两台模拟器都同时关闭了菜单和详情。另一种键盘处理会导致标题获焦时无法使用 Esc 关闭编辑器，本版沿用工作台原有的 Esc 处理。

ARM64 真机和正式签名待验证。

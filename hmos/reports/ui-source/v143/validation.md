# v143 / dev133 分类与阶段菜单的键盘操作

2026-12-04 · `0.1.0-hmos-dev.133` · `1000133` · `codex/ArkTsUI`

## 实现

- Flutter 的分类和阶段选单使用单独的弹层。鸿蒙使用与字段等宽的 ArkUI 锚定弹层，并将菜单加入详情和编辑器的退出顺序。按 Esc 或系统返回先关闭当前菜单，选项仍调用原有的分类、阶段或草稿操作。[Flutter 下拉菜单](https://github.com/flutter/flutter/blob/559ffa3f75e7402d65a8def9c28389a9b2e6fe42/packages/flutter/lib/src/material/dropdown.dart#L483) · [ArkUI Popup 控制](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-universal-attributes-popup.md#bindpopup)

## 模拟器验证

- API 26 x86_64 窄屏 5555 和宽屏 5557 均复现 v142 的 Esc 同时关闭分类菜单和详情。
- v143 在两台模拟器上均通过详情的分层退出。先按 Esc 关闭分类菜单，再按一次关闭详情。用 Tab 进入分类字段后，Enter 打开菜单并聚焦已选项，方向键与 Enter 可以改选实验室。
- 两台模拟器都验证了系统返回和点击菜单外区域先退出阶段菜单。触控改选「验证中」后字段即时更新，确认保存并重启后读回「实验室」和「验证中」。
- 新建编辑器在两台设备上均通过键盘打开分类菜单，按 Esc 后焦点回到分类字段。触控选择小项目并保存后，重启读回「小项目」与「推进中」。布局快照确认详情和新建编辑器的菜单与对应字段等宽，误差在 1 像素以内。
- 草稿列表和附件导入核对弹窗的 Tab 与 Esc 回归在两台设备上通过。退出弹窗后，`Ctrl+N` 仍聚焦新建标题，Esc 可关闭标题获焦的编辑器。

## 构建

- 标准包和隔离包均完成 API 26 构建，核对了 165 个源码和配置输入。标准包包含 ARM64 与 x86_64，复用与 v142 逐字节一致的 Rust 静态库。模拟器使用 x86_64 隔离包和单独的合成资料库。
- 1,549 项 ArkTS 模型与工具测试通过。新增断言覆盖 Esc 和系统返回优先关闭下拉菜单，并检查旧菜单的退出通知不会关闭随后打开的另一菜单。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,687,324 | `83fd9d1a470e02ddcf9f03a13c4153f4c4c77abfa4c143f167de17d9c89035f7` |
| x86_64 隔离测试 HAP | 43,449,101 | `f6cf327ab8f3be99f13f78ddc0b215f5329bdfb7c083d61c9ee2c282d3868a9c` |

ARM64 真机和正式签名待验证。

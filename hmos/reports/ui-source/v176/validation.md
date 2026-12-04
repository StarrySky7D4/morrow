# v176 / dev166 工作台菜单初始焦点

2026-12-04 · `0.1.0-hmos-dev.166` · `1000166` · `codex/ArkTsUI`

## 实现

- 工作台共用菜单打开时，由 ArkUI 把焦点放到已选且可用的条目。没有符合条件的已选项时，聚焦首个可用条目。排序和阶段沿用现有选中标记，使用方向键上下移动，Enter 调用原来的操作。 [Flutter 排序菜单](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/pages/card_order.dart#L113-L150) · [Flutter 阶段菜单](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/pages/workspace_pages.dart#L104-L126) · [ArkUI 菜单键盘处理](https://github.com/openharmony/arkui_ace_engine/blob/OpenHarmony-6.0-Release/frameworks/core/components_ng/pattern/menu/menu_item/menu_item_pattern.cpp#L1595-L1622)
- 分区导航、恢复、卡片更多和卡片右键菜单复用同一套焦点规则。继续使用原生菜单的主题边线、指针位置和关闭回调。 [Flutter 导航菜单](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L2208-L2223)

## 模拟器验证

两台 API 26 x86_64 模拟器使用隔离测试库。窄屏为 1320 × 2232，宽屏为 3184 × 2232。截图和布局树保存在 `hmos/.build/v176-keyboard-actions/`。

两种宽度均在 v175（`25b7610d`）复现焦点停在恢复菜单外层。按两次下键后仍停在外层，Tab 将焦点放到首个菜单项，随后 Enter 可打开草稿。v176 打开菜单时直接聚焦首项，按下键与 Enter 可进入待核对编辑。分别从待核对编辑和菜单本身按 Esc，焦点均回到恢复入口。菜单打开期间 `Ctrl+N` 和 `Ctrl+K` 仍受当前菜单约束。

- 两种宽度均用 Enter 打开排序，从当前的「最近添加」下移至「标题排序」并确认。再次打开排序时焦点位于「标题排序」，向上选择可以恢复「最近添加」，焦点回到排序按钮。
- 窄屏使用 Enter 打开分区菜单，从首项向下移动到「小项目」，确认进入该分区。
- 两种宽度均在隔离库中新建测试项目。阶段菜单初始聚焦「推进中」，向上选择「计划中」后确认。重启并搜索同一张卡片，阶段仍为「计划中」。
- 两种宽度的卡片更多菜单均从「查看详情」开始，向下跳过不可用的前移和后移，向上返回后可按 Enter 打开同一卡片。Shift+F10 打开的原生菜单同样聚焦「查看详情」，Esc 能关闭。鼠标右键后点选也可打开同一卡片。

首轮排序操作在触控焦点下发 Enter 未能打开选单，先用 Tab 切入键盘模式后完成复测。项目验证保留了分类字段在滚动范围外及测试工具误判原生菜单标识时的失败日志。续测滚动确认同一草稿的分类，并核验同一卡片的系统菜单和重启读回。

## 构建

ArkTS 模型和工具共 1,612 项通过。新增断言覆盖优先聚焦当前可用项、跳过已禁用项及无可用项。两个包各核对 167 项构建输入，ARM64 与 x86_64 Rust 静态库摘要与 v175 一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 73,224,604 | `b67826786f6b0001ba492a36888caea4a18ce89a21a0bfd626bdbb7a1eb6c4f1` |
| x86_64 隔离测试 HAP | 43,894,152 | `d2e9d44d907647edd6715fc9dd4804f13ebd78d57ee43753fc71887a4b7c2f8e` |

实体键盘、屏幕阅读器、ARM64 真机和发布签名待验证。

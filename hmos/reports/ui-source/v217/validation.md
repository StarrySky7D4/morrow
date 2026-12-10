# v217 / dev207 语言与材质来源菜单

2026-12-11 · `0.1.0-hmos-dev.207` · `1000207` · `codex/ArkTsUI`

## Flutter 对照

- 语言和材质来源改用卡片分类、项目阶段共用的主题输入框。标签浮在边线上，控件聚焦或展开时使用当前主题色。弹出列表按需创建条目，打开时定位当前选项。 [Flutter 语言选择](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L3400-L3419) · [ArkUI List](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-container-list/) · [ArkUI Repeat](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-rendering-control-repeat/)
- 材质来源保留已有的组件 ID 和跟随链。当候选会形成循环时，菜单保留该项并显示本地化原因，原生按钮将其禁用。当前组件自身仍从选项中排除。选中和应用时复用原有跟随图校验，旧版继承关系继续参与校验。 [Flutter 材质来源](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/component_material_page.dart#L332-L399)

## 模拟器复测

宽屏 3184 × 2232 的 5557 先用 dev206 保存「首页引导跟随搜索框」。编辑搜索框时，旧菜单跳过首页引导。升级 dev207 后，同一个来源菜单显示「首页引导 · 会形成循环」。点按该项保持菜单和原选择，方向键跳过禁用项，回车选中「空间外观」。菜单支持滚动到「没有找到匹配的想法」。Esc 仅关闭菜单并聚焦来源框，回车再次打开。测试结束时取消搜索框草稿，解除首页引导的临时跟随并重新打开核对。

窄屏 1320 × 2232 的 5555 对照语言选择框的原生样式和新版浮动标签。在新版选择俄语后完全重启，列表打开时直接显示并选中末行俄语。Esc 返回语言选择框，回车可重新打开，方向键上移到葡萄牙语，随后恢复系统语言。共用控件在新卡草稿中把分类从实验室切换到小项目，确认读回后放弃空白测试草稿。

初次候选在实测中出现 Esc 后无法用回车或空格再次打开语言菜单，以及材质来源菜单为空。修订版在选项布局完成后移交焦点，明确处理键盘激活，并从当前材质数据生成菜单。窄屏安装修订包时收到空间不足错误 `9568288`。回收三份与本机留档 SHA-256 一致的截图副本后，`/data` 可用量增加 4,860 KiB，重试成功。原始日志和截图位于本机 `hmos/.build/v217-settings-selectors/`。

## 构建与回归

- 1,670 项 ArkTS 与工具测试通过。回归覆盖直接和间接循环、旧版继承以及弹窗首先关闭当前菜单的行为。
- 验证 184 项应用构建输入和两套 HAP 的版本号、包名及架构。413 项原生输入与 Git 索引一致，两种架构复用 dev206 的 Rust 静态库。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准双 ABI | 74,605,034 | `bc9678b6ea6c6c30e6ae0f71e783e318920286e64f267ca9ffecd9f373d4b860` |
| x86_64 隔离测试包 | 45,042,676 | `d6e84a13c4eff70f0dc67e9e440a412a781cf2062611eb1cbdd20dcfb4b9b5f6` |

签名 ARM64 真机和读屏播报待验证。

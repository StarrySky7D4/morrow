# v138 / dev128 卡片详情里的 Codex 入口

2026-12-03 · `0.1.0-hmos-dev.128` · `1000128` · `codex/ArkTsUI`

## 实现

- 卡片详情将「问 Codex」「删除」「编辑」「完成」按 Flutter 源码分组，沿用工作台的主题圆角和底部间距。复制、插件任务与收藏在详情的辅助操作区。[Flutter 详情操作](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L5186-L5218) · [Flutter 弹窗间距](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/appearance.dart#L813-L834) · [Flutter 按钮圆角](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L591-L615)
- 「问 Codex」等详情退场后核对当时展示的卡片 ID 和修订，把匹配卡片加入当前会话的待发送引用。窄屏使用现有助手弹层，宽屏使用工作台右栏。发送继续从会话的确认入口发起。[Flutter 详情到会话的衔接](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/pages/codex_cards.dart#L47-L65)

## 验证

- API 26 x86_64 窄屏模拟器 5555 与宽屏模拟器 5557 均安装版本号 `1000128` 的隔离包。首轮截图显示主操作被拆到两行。最终截图与界面树确认四个主操作在同一行，完成按钮使用主题圆角。
- 两台模拟器均从详情选择「问 Codex」，分别在弹层和右栏接收引用。夹具有两张同名、正文不同的卡片，界面用所选卡片 ID 显示引用。打开引用、回到详情并再次点击，只保留一份引用。重启后从同一会话读回引用。整个操作中发送按钮维持停用，会话问答列表为空。
- 1,542 项 ArkTS 模型与工具测试通过。新增回归执行实际页面方法，核对退场时序、同名卡片身份、卡片修订在退场期间变化及普通关闭路径。
- 标准包和隔离包均完成 API 26 构建。对照 163 个应用构建输入，ARM64 与 x86_64 的 Rust 静态库与 v137 逐字节一致。隔离包只替换应用标识并预置两张合成卡片。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,601,263 | `40fd73433b245408226540d9c8b985cd205610aa0bab734827692295dbc27fd9` |
| 隔离测试 HAP | 72,603,681 | `1257365042ced2aa1590d16f4e6431f89846270a2589567a82adba55ec0a05a0` |

ARM64 真机与正式签名待验证。

# v155 / dev145 工作台卡片键盘操作与焦点恢复

2026-12-04 · `0.1.0-hmos-dev.145` · `1000145` · `codex/ArkTsUI`

## 实现

- 概览和分类列表的卡片标题使用原生按钮，保留标题的字号和截断规则。Tab 可进入标题，Enter 和空格可打开详情，卡片正文仍可点击。更多和收藏保留各自的入口。[Flutter 卡片入口](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L2788-L2802)
- 从工作台打开详情或新建编辑器时，记下当前聚焦的搜索框或卡片标题。弹窗退出后，在同一资料库和分区恢复原控件的焦点。搜索框通过键盘导航或程序获得焦点时保持软键盘收起。[Flutter 弹窗路由](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/appearance.dart#L843-L871) · [ArkUI 焦点控制](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/application-dev/reference/apis-arkui/arkts-apis-uicontext-focuscontroller.md#requestfocus12)

## 模拟器验证

- API 26 x86_64 窄屏 5555 的 v154 对照中，关闭新建编辑器后焦点落在工作台根容器。连续 36 次 Tab 遍历了更多和收藏按钮，未进入卡片正文。
- v155 在窄屏 5555 和宽屏 5557 分别实测 Ctrl+K 聚焦搜索、Ctrl+N 聚焦新编辑器标题、Esc 恢复搜索框。两个窗口均可用 Tab 聚焦概览卡片标题，用 Enter、空格和点击打开同一张卡片。两次键盘打开详情后按 Esc 均回到对应标题。
- 两个窗口的灵感收件箱均实测 Tab 到标题、Enter 打开详情、Esc 回到标题，再按 Tab 和 Enter 打开更多菜单。关闭菜单后点击卡片正文，仍可打开同一张卡片。
- 窄屏概览中，对照的卡片外框为 `[35,1607][1283,1968]`。v155 保持相同外框和 49 px 标题行高，并令标题按钮覆盖文字所在行的可用宽度。
- 模拟器覆盖安装时报告存储空间不足。保留数据重装后，测试包无法核实旧测试库的保护密钥。本轮通过同一隔离包中的新测试库验证，保存真实草稿后使用该卡片执行操作。

## 构建

- 1,567 项 ArkTS 模型及工具测试通过，包含焦点只恢复一次、资料库切换和其他弹窗出现时的焦点保护。
- 标准包与隔离测试包各核对 165 项源码和配置输入。标准包包含 ARM64 和 x86_64，两架构的 Rust 静态库与 v154 的 SHA-256 一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,763,357 | `c3a097cb0930ee890c2e178a7bd2ae62fcce4278768d10c29a57c83f211d66e3` |
| x86_64 隔离测试 HAP | 44,285,486 | `651a1e8b2b23187cbb8ff3d2b3947f38101ce9c6780e1dc95e9b1e03c16dc13f` |

实体设备、正式签名和覆盖升级待验证。

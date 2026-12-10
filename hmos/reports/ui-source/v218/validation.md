# v218 / dev208 字体设置与系统字体目录

2026-12-11 · `0.1.0-hmos-dev.208` · `1000208` · `codex/ArkTsUI`

## Flutter 对照

- 字体页先显示已应用字体，系统字体名称使用 54 vp 的主题输入框。应用、导入、恢复默认分别使用填色、描边和文字按钮，按可用宽度换行。导入图标复用鸿蒙附件入口的图标。手动填入未安装的字体名称仍按系统规则回退。 [Flutter 字体设置](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/fonts/font_settings.dart#L69-L174)
- ArkGraphics2D 读取设备系统字体描述符，按字体家族去除粗细和斜体重复项。系统字体菜单使用共用主题下拉框。选取或输入名称时只预览样例，应用后沿用 Rust 偏好保存回执更新当前字体。恢复默认会清空待应用的预览，手动输入沿用原 UTF-8 序列化限制。 [ArkGraphics2D 字体描述符](https://developer.huawei.com/consumer/en/doc/harmonyos-references/js-apis-graphics-text/) · [旧枚举的设备限制](https://developer.huawei.com/consumer/en/doc/harmonyos-references/arkts-apis-uicontext-font/)

## 双模拟器验证

在 1320 × 2232 的 5555 和 3184 × 2232 的 5557 上，dev207 的旧菜单各只有 HarmonyOS Sans。dev208 的首屏已列出 HarmonyOS Sans Condensed、HarmonyOS Sans Digit 等字体，向下滚动可见 Noto Sans 的多个字体家族。

两端选择 HarmonyOS Sans Condensed 后，当前字体仍显示默认，样例已改变。应用、完全重启、恢复默认均读回预期名称。按同一首行文字的深色像素横向跨度取样，窄屏由 499 像素缩至 413，宽屏由 478 缩至 396。重启后保持 Condensed 的跨度，恢复默认后回到各自的原值。窄屏另在已保存默认字体时预览 Condensed，点击恢复默认后清空了待应用的名称。

窄屏通过系统选择器导入旧验证保留的 `Morrow-v34-HomemadeApple.ttf`。导入前在设备上复核原件 SHA-256 为 `b311f042e9ae6dbb327b23ac0476b16b2e98a041754541a7773fbab3b3279906`。重启读回文件名，首行手写样例与导入后逐像素一致。测试结束后恢复默认字体。 [原 TTF 样本记录](../v34/validation.md)

窄屏第一次安装收到空间不足错误 `9568288`。回收五份与本机留档 SHA-256 一致的截图副本，`/data` 可用量由 654,020 KiB 变为 658,608 KiB，重试安装成功。本机报告目录为 `hmos/.build/v218-font-settings/`，包含原始日志与截图。

## 构建与回归

- 1,672 项 ArkTS 与工具测试通过，包括按家族去重、拒绝无效家族名，以及输入法预编辑期间的菜单保护。
- 验证 184 项应用构建输入和两套 HAP 的版本号、包名及架构。413 项原生输入与 Git 索引一致。双架构复用 dev207 的 Rust 静态库。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准双 ABI | 74,639,682 | `a40bf9adfb53d6afcbbede5bffaf9bfab3afeae10217134df52212a6026aaba7` |
| x86_64 隔离测试包 | 45,077,320 | `1047776b73ae6e5417d8695a23e2285c367e4ffb0b21af7e6fb6968aafdefcaf` |

本轮像素核对覆盖字体页样例。全页面字体覆盖、签名 ARM64 真机和真实输入法组合输入待验证。

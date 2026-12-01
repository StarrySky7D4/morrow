# v44 设置过渡与正文边线

2026-12-02 的 HMOS 调试版为 `0.1.0-hmos-dev.34` / `1000034`。工作台与设置过渡沿用同一画布，当前页面淡出后才呈现下一页。完整切换为 320 毫秒，使用 Flutter 的两段曲线及 12 vp 位移。系统报告减少动效或应用进入后台时，过渡会直接到达目标页面。设置页采用 Flutter 的水平留白阈值和 920 vp 内容上限。[Flutter 过渡](https://github.com/StarrySky7D4/morrow/blob/0d4789e4485f8c90247efe60ef1f2ff7c7dd31de/lib/settings_page_transition.dart) · [Flutter 设置页](https://github.com/StarrySky7D4/morrow/blob/0d4789e4485f8c90247efe60ef1f2ff7c7dd31de/lib/settings_surface.dart) · [ArkUI 帧动画](https://developer.huawei.com/consumer/en/doc/harmonyos-references/js-apis-animator/)

正文只画外部面板边线。文本区、Markdown 表格、曲单和歌词使用隐藏滚动条的配置，沿用已有滚动容器与编辑操作。[Flutter 正文](https://github.com/StarrySky7D4/morrow/blob/0d4789e4485f8c90247efe60ef1f2ff7c7dd31de/lib/main.dart#L5496-L5577) · [ArkUI 滚动条](https://developer.huawei.com/consumer/cn/doc/harmonyOS-references/ts-basic-components-textarea/)

## 模拟器对照

Pura X View2，HarmonyOS 7.0.0.106 SP1，API26 x86_64，440 vp。画面对照使用浅色主题。

| 场景 | 观测 |
| --- | --- |
| 双向过渡 | 打开和关闭设置均采集 16 帧。打开序列的 `04.png` 中工作台已淡至接近画布，`05.png` 已呈现设置。关闭序列的 `04.png` 可见设置已淡出至共享画布上，最后回到工作台。 |
| 滚动位置及焦点 | 退出设置后，同一张工作台卡片仍位于 y=1275 px。重开设置时，「此刻的小事」标题仍位于 y=1852 px。从字体设置按 Esc，回到同一进程中的工作台。 |
| 正文边线 | dev.33 和 dev.34 均打开同一既有草稿，正文范围为 `[186,1637,1134,1821]` px，读回相同的 46 个 UTF-16 单元。在 y=1694–1800 px，正文右侧 3 px 与内侧采样的 RGB 均值差从 14.040 降为 0.040。关闭编辑器后草稿计数仍为 4。 |

原图、`body-border-samples.json`、双向帧及设备日志保存在 `hmos/.build/v44-settings-motion/`。首次基线脚本读到的草稿行底部按钮被裁出屏幕，滚动草稿列表后采得两版对照。

## 构建与回归

- 1345/1345 项通过，61 个测试文件，190 项输入的执行前后摘要一致。新增 5 项检查覆盖双向曲线、反向打断、减少动效、动画取消和设置首页滚动位置。
- API26 未签名调试 HAP 构建成功。安装测试的 `dev34-candidate.hap` 为 32,045,097 字节，SHA-256 为 `022037192D7F7D0EC25A4CE79705C4DA77ADA29E45304871054B3F616B6326A5`。复用 v43 的 x86_64 和 ARM64 Rust 静态库。
- 本轮像素对照覆盖正文输入区。深色、其他材质、宽屏、ARM64 真机和系统动效开关联动待验证。

# v215 / dev205 设置页玻璃与侧栏选中效果

2026-12-11 · `0.1.0-hmos-dev.205` · `1000205` · `codex/ArkTsUI`

## Flutter 对照

- 「组件与卡片」列表采用 Flutter 的 16 vp 圆角、20 vp 条目间距、双行文字和尾部箭头。普通条目、材质预览所在的设置面板、玻璃参数和提示文字区接入共用玻璃底色、模糊、外阴影和边光。普通描边作为绘制层处理，保持内容内距独立。超透条目使用普通面板的透明度，扁平液体玻璃条目使用共用光边。 [Flutter 组件列表与设置分组](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/component_material_page.dart#L81-L153) · [Flutter 玻璃装饰](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/appearance.dart#L563-L699)
- 列表按可见区域创建条目。返回时根据组件 ID 和视口内偏移恢复位置。选中侧栏项使用 Flutter 的 `−1` 深度，保留原导航入口、键盘焦点和辅助功能上的选中状态。 [ArkUI Repeat 列表](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-rendering-control-repeat/) · [ArkUI 列表定位](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-container-scroll/) · [Flutter 侧栏选中项](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L2144-L2198)

## 界面和操作复测

使用同一隔离应用数据，在 1320 × 2232 的 5555 与 3184 × 2232 的 5557 复测。超透与液体玻璃列表均比较了 dev204 和 dev205 实际截图。「侧边导航」条目按 72 vp 高度、20 vp 间距显示。在条目右半边取避开文字和箭头的水平像素样本。超透模式下，条目上沿内第 37 像素行与上方空隙样本的平均红色通道绝对差，从窄屏的 13.73 降到 0.44，宽屏从 17.34 降到 0.89。液体玻璃截图显示沿圆角的光边，底色透出当前画布。

两端从「底部提示与歌词」的材质页返回后，原条目的上沿都恢复到进入前的物理像素位置。宽屏用 Tab 选中「首页引导」，用 Enter 打开。窄屏开启局部材质并选择超透，取消后读回跟随主题。

宽屏新拟态下，「概览」与「小项目」切换后各自成为唯一的辅助功能选中项。以同一条目坐标取样，选中项上沿内第 1 像素行的平均红色通道由约 236 降至 217，内侧第 37 像素行保持一致。验证结束后恢复扁平磨砂和概览。

宽屏首次安装收到系统空间不足错误 `9568288`。逐份核对 SHA-256 后回收了模拟器临时目录中的三个截图副本，本地留档完整。模拟器 `/data` 可用量实际增加 9,560 KiB，重试安装成功。原始记录和截图位于本机 `hmos/.build/v215-glass-settings`。

## 构建与回归

- ArkTS 与工具测试 1,666 项通过。滚动回归还验证了列表重排后仍按原组件 ID 恢复。
- 核对 182 项应用输入与 413 项原生输入。ARM64 和 x86_64 的 Rust 静态库与 dev204 字节一致，两套 HAP 均通过包内容校验。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准双 ABI | 74,520,715 | `93398aef72f7cf02514fd9d387258463d82be51ea96ef23a3b0aa23105d0c197` |
| x86_64 隔离测试包 | 44,958,353 | `6fd3e79cf8ab05736c37943c20ba3bc93ea204fdd6bff9687de9efb31ea4dcf2` |

本轮像素对照覆盖组件材质列表与工作台侧栏。其他页面的框线、不同主题组合以及签名 ARM64 真机仍待验证。

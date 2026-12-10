# v213 / dev203 外观选项与风格预览

2026-12-11 · `0.1.0-hmos-dev.203` · `1000203` · `codex/ArkTsUI`

## Flutter 对照

- 对照 Windows test.58 的风格选择器。七种预览各自使用 42 vp 色卡、24 vp 样片，以及参照中的图标、填色、描边、圆角和阴影。新拟态样片绘制两侧阴影，沿用项目已有的 MaterialIcons 字体。 [Flutter 风格选择器](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/visual_style_picker.dart)
- 风格展开项、风格选项、玻璃材质、背景画布和主题色调使用 Flutter 的正负深度。新控件的浮起绘制限制在外侧 6 vp，与原布局和触控区域分离。深度切换从当前帧接续，减弱动效时直接应用末态。 [Flutter 控件光影](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/neumorphic_controls.dart) · [Flutter 绘制范围](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/surface_paint_boundary.dart) · [ArkUI Canvas 滤镜](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-canvasrenderingcontext2d/)

## 模拟器对照

5555 为 1320 × 2232，5557 为 3184 × 2232。两端扩展设置均检查了七种图标和样片尺寸。宽屏的窄侧栏按可用宽度隐藏样片。两端复测了画布、玻璃材质和色调选择，在深色设置下用键盘选中工业风，并在重启后读回该风格与色调。检查结束后恢复扁平、白色、磨砂和默认画布。

在同一浅色新拟态设置中，按风格展开项上沿对齐截图。表内数值为上沿内侧 1、4、10、18 个物理像素处的 RGB 加权亮度中位数。外侧第 2、4 像素的中位数在各自设备上保持一致。截图中原单条边线位置变为逐步过渡的内侧阴影。

| 设备 | dev202 | dev203 |
| --- | --- | --- |
| 5555 | 236.57 / 251.43 / 251.43 / 252.14 | 240.36 / 244.43 / 250.43 / 252.14 |
| 5557 | 233.93 / 248.79 / 248.79 / 248.79 | 236.71 / 241.71 / 246.79 / 248.79 |

证据存于本机 `hmos/.build/v213-appearance-style`。本轮设备对照覆盖外观设置及其侧栏入口。全页面框线与签名 ARM64 真机仍需验证。

## 构建与自动测试

- ArkTS 界面与工具 1,665 项通过。第一版回归检出了原共用凹陷组件的绘制范围问题。最终实现将浮起限定在明确提供外绘空间的控件，兼容原先的凹陷调用。
- 核对 179 项应用输入及 411 项原生输入。两种 ABI 的 Rust 静态库逐字节复用 dev202，Rust 测试沿用该版本的证据。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准双 ABI | 74,325,201 | `3aae64f6cfb91e5352b0c7a7ed772d3b927f1f7d1a5dbb17049d0f7a332d3afe` |
| x86_64 隔离包 | 44,790,007 | `c30f5395649066075ae2a11058e7ab822928bac7078ebf29c19f8100a8c9c036` |

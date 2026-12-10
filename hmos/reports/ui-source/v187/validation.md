# v187 / dev177 液体画布静态背景折射

2026-12-10 · `0.1.0-hmos-dev.177` · `1000177` · `codex/ArkTsUI` · 基线 `d8190a5d`

## 实现

Flutter 的 Impeller 着色器用圆角轮廓的距离和法线计算外圈采样，画布深度为 4 vp。鸿蒙用 ArkGraphics2D 带纹理坐标的三角网格实现相同的静态光源、边缘衰减和采样位置。在边缘使用最高约 2 vp 的网格间隔。中央区域直接显示原背景，折射之后应用原模糊、底色和边光。[Flutter 画布滤镜](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/liquid_glass.dart#L169-L200) · [折射着色器](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/shaders/liquid_glass.frag)

ArkUI 的组件快照仅取应用自己的背景节点。默认光晕、纸感或图片解码完成后，可以在同一背景版本上采样。尺寸、外观和图片身份变化后重新采样，释放旧图像。每次只发出一个快照请求，较大的画布下采样到约 200 万像素。[组件快照](https://developer.huawei.com/consumer/cn/doc/harmonyOS-faqs/faqs-arkgraphics-2d-17/) · [ArkGraphics2D 绘制](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/arkts-geometric-shape-drawing/)

## 折射测量

将正式绘制组件装入 API 26 x86_64 独立程序，比较 174 × 144 vp 的原始条纹和折射条纹。以横向黑白转换点为坐标，逐点对照 Flutter 着色器的采样公式。

| 屏幕与条纹来源 | 左侧首条位移（px） | 右侧末条位移（px） | 中部最大位移（px） | 23 个坐标平均误差（px） |
| --- | ---: | ---: | ---: | ---: |
| 1320 × 2232 · ArkUI 色块 | −9.519 | +8.545 | 0.000 | 0.004 |
| 3184 × 2232 · ArkUI 色块 | −9.170 | +8.481 | 0.128 | 0.035 |
| 3184 × 2232 · Canvas 绘制 | −9.191 | +8.480 | 0.137 | 0.035 |

## 应用复查

窄屏使用合成条纹图片，宽屏使用内置纸感背景。两台设备从 v186 升级到 v187 后都保留了画布开关设置，完成卡片详情、编辑器和返回工作台的操作。开启时，概览、详情和编辑器的对应边界坐标最多相差 1 个物理像素。

窄屏开启液体画布时，两版图片边缘取样的平均亮度差为 8.93。关闭时，相同边缘取样一致。窄屏关闭场景的工作台滚动位置发生变化，面板边界采用开启场景比较。

## 构建与回归

ArkTS 模型和工具测试 1,625 项通过。快照测试覆盖序列化、尺寸变化、过期结果和退出后的释放。标准包含 ARM64 和 x86_64，隔离包使用独立应用标识和 x86_64。核对 171 项应用构建输入与 410 项原生输入，沿用 v186 对应的 Rust 静态库。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准包 | 73,405,498 | `c55ddeaf46cda818dd0c4a1d0a7d4421ae7970d552efc55de5e258fed48f306c` |
| x86_64 隔离测试包 | 44,042,608 | `308452e27c3d7e630acf81e0b59aa6acdefce3d3a604fd91399ca9f0d92fc2dd` |

折射覆盖全局静态画布。独立面板和动态背景的折射仍待实现，ARM64 真机待验证。截图、像素采样与构建日志位于 `hmos/.build/v187-liquid-refraction/`。

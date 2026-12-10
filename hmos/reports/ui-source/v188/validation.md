# v188 / dev178 卡片弹窗背景折射

2026-12-10 · `0.1.0-hmos-dev.178` · `1000178` · `codex/ArkTsUI` · 基线 `b776e98d`

## 实现

卡片详情和编辑器使用液体玻璃材质时，鸿蒙在面板就位后裁取应用工作台的对应区域。圆角外圈按 Flutter 的 9 vp 深度、边缘衰减、光向和按压量计算采样位置。折射层复用现有遮罩颜色，再由弹窗应用模糊、底色与边光。[Flutter 弹窗滤镜](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/liquid_glass.dart#L169-L200) · [折射着色器](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/shaders/liquid_glass.frag)

采样保留面板的亚像素位置，单次请求限制在约 200 万采样像素。尺寸或背景版本变化后重新采样，关闭或换页时释放旧图像。快照不可用时，弹窗继续使用原生模糊背景。[组件边界](https://developer.huawei.com/consumer/en/doc/harmonyos-references/js-apis-arkui-componentutils/) · [组件快照](https://developer.huawei.com/consumer/cn/doc/harmonyOS-faqs/faqs-arkgraphics-2d-17/) · [ArkGraphics2D 绘制](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/arkts-geometric-shape-drawing/)

## 模拟器复查

API 26 x86_64 独立探针使用合成条纹验证实际画面裁取。加入遮罩后，重画的边缘中段与实拍背景的红色通道平均绝对差为 0。折射打开后，窄屏和宽屏同一边缘取样分别变化 45.094 和 4.844，中央取样均为 0。

在同一隔离应用和同一张测试卡上对比 v187 与 v188。窄屏使用合成条纹，宽屏使用内置纸感，关闭全局画布折射以单独观察弹窗。两台模拟器完成详情、进入编辑器、关闭编辑器、重开详情和点击遮罩关闭。两版面板对应边界最多相差 1 个物理像素。

| 屏幕与面板 | 左侧内边缘平均 RGB 差 | 右侧内边缘平均 RGB 差 | 中央取样平均 RGB 差 |
| --- | ---: | ---: | ---: |
| 1320 × 2232 · 卡片详情 | 2.033 | 2.497 | 0 |
| 1320 × 2232 · 编辑器 | 2.034 | 2.451 | 0 |
| 3184 × 2232 · 卡片详情 | 1.108 | 0.726 | 0 |
| 3184 × 2232 · 编辑器 | 0.436 | 待同位置复测 | 0 |

窄屏两个弹窗及宽屏详情的外侧取样平均差均低于 0.01。宽屏编辑器的右缘覆盖设置栏，两次的设置栏滚动位置不同，右缘像素待对齐后复测。

## 构建与回归

ArkTS 模型和工具测试 1,628 项通过。新增检查覆盖裁取的亚像素坐标、按压折射、面板移动后废弃快照和关闭后释放。两套 API 26 项目各完整执行 34 个构建任务。核对 172 项应用构建输入、410 项原生输入，使用 v187 相同的 ARM64 与 x86_64 Rust 静态库。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准包 | 73,454,069 | `316609750404f204bc89b43a95a647b2ab6d2f1a624ea0615c02c4c271defeb4` |
| x86_64 隔离测试包 | 44,091,179 | `e9055b239c5f1b46eb593266708d6bafbeea460a28bf695436c59b82cfc86dbe` |

弹窗折射仅覆盖卡片详情、编辑器和静态工作台背景。动态图、视频、其他弹窗及 ARM64 真机仍待验证或实现。截图、像素测量与构建日志位于 `hmos/.build/v188-dialog-refraction/`。

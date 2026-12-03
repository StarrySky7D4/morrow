# v158 / dev148 组件材质页

2026-12-04 · `0.1.0-hmos-dev.148` · `1000148` · `codex/ArkTsUI`

## 实现

- 组件页先显示主题渐变上的玻璃预览，再显示材质来源、自定义开关及应用、重置、取消按钮。默认透明的底部提示预览只显示预览内容。下方独立的玻璃质感区域提供样式、模糊、不透明度、深度、圆角和染色设置。[Flutter 组件页布局](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/component_material_page.dart#L467-L765) · [Flutter 预览图标](https://api.flutter.dev/flutter/material/Icons/auto_awesome_outlined-constant.html)
- 显式选择超透、液体玻璃或磨砂时，将 Flutter 的预设写入当前草稿。选择跟随主题会保留已有模糊与不透明度。初次打开的组件以当前主题为起点，已保存的局部参数沿原偏好读取。[Flutter 新草稿初始化](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L3224-L3252) · [Flutter 样式预设](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/component_material_page.dart#L606-L667)
- 全宽来源下拉显示实际跟随关系。鸿蒙保留筛除循环来源的行为，跟随其他组件时锁定自身的参数输入，解除跟随后可以继续调整自己的草稿。组件列表返回时恢复滚动位置。主题接管材质时，提示文字仍可编辑。[Flutter 来源选择](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/component_material_page.dart#L340-L410) · [ArkUI 原生下拉](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/application-dev/reference/apis-arkui/arkui-ts/ts-basic-components-select.md)

## 对照与复测

- v157 窄屏对照确认旧页在预览下使用独立下拉选择玻璃样式。首页引导读回模糊 22、不透明度 41%，圆角沿用主题的 24。
- 首个 v158 构建覆盖安装后，两台模拟器都读回原测试卡。宽屏选择来源后预览和开关响应，跟随关系文案未刷新。窄屏重置后，样式按钮的可用状态仍被报告为启用。保留首轮记录，并修正响应式文案和控件禁用状态。
- 将最终 v158 隔离包覆盖安装到 API 26 x86_64 窄屏 5555 和宽屏 5557，两边均保留测试卡及已保存设置。
- 5555 实测超透预设为模糊 1、不透明度 10%，液体玻璃为 6、18%，磨砂为 22、76%。改为跟随主题后保留 22、76%。取消样式修改及取消重置均读回原不透明度 41%。重置草稿会禁用样式按钮和滑块。
- 5555 用 Tab 进入液体玻璃选项并按 Enter，确认参数变为 6、18%。应用并重启后读回同一预设，继承圆角仍为 24。已复核首屏预览与选中样式的截图。
- 5557 设置首页引导跟随搜索框、搜索框跟随侧边导航。跟随关系同步显示，切回侧边导航时菜单筛除了会成环的来源。选择样式和调整滑块在跟随期间禁用，重启后保留跟随关系。底部提示的默认预览没有独立玻璃面板，返回列表时原底部提示行仍在视口内。

## 构建

- 最终源码的 1,582 项模型和工具测试通过，覆盖材质预设、旧值保留、循环拦截、主题接管及返回列表后的滚动位置。
- API 26 标准包和 x86_64 隔离测试包各核对 166 项源码与构建输入。标准包包含 ARM64 和 x86_64，两架构的 Rust 静态库与 v157 的 SHA-256 一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,858,069 | `2c01681905c8e7130d417b84172b55676b955ba17a794c45281b7d603be1f16b` |
| x86_64 隔离测试 HAP | 44,380,214 | `f0b1c574191548af2e0aebc5d3bc7cc35568a6f68e286710df161c189060604f` |

实体设备与正式签名待验证。

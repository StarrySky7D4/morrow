# v156 / dev146 色彩罗盘

2026-12-04 · `0.1.0-hmos-dev.146` · `1000146` · `codex/ArkTsUI`

## 实现

- 主题色、纯色背景和组件材质共用 460 vp 上限的玻璃弹窗。打开时保留原工作台或设置页面，关闭后回到原入口。色盘采用环形色相、径向饱和度和独立的明度，保留明度降到零之前的选色位置。[Flutter 色彩罗盘](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/color_compass.dart#L55-L221) · [ArkUI Canvas 渐变](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-components-canvas-common-method/)
- HEX 接受前导 `#`，也可直接输入六位色值。回车和勾号用于预览，应用按钮在弹窗退出后提交。主题预览只改变当前画面，取消和主题接管都会丢弃这次预览。纯色背景在应用时写入，组件配色先进入原材质草稿。[Flutter 主题色与纯色背景](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L1155-L1189) · [Flutter 组件配色](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/component_material_page.dart#L438-L454)

## 模拟器验证

- 窄屏 5555 的 v155 对照会离开原设置页。初始色 `#7662BA` 降到零后再拉满，色值变为白色 `#FFFFFF`。
- v156 的窄屏 5555 和宽屏 5557 均保留原页面。非法 HEX 显示错误，输入 `336699` 后按 Enter 将 `#336699` 预览到原界面。拉到零得到 `#000000`，拉满回到同一色相的 `#55AAFF`。拖动色盘会更新预览。
- 两个窗口按 Esc 后均恢复原色和入口焦点，随后可用 Enter 重新打开。首个候选仅恢复逻辑焦点，补齐键盘焦点激活后保留此回归用例。应用主题色后重启分别读回 `#AE3A63` 和 `#246BA9`。
- 窄屏系统键盘上缘为 y=1290 px。弹窗下缘为 y=1230 px，HEX 输入和应用按钮均可见，键盘弹起时可直接点取消。
- 在 5557 为纯色背景应用 `#D8E7D0`，重启后读回，主题色仍为 `#246BA9`。在 5555 为首页引导选择 `#388FB3`，取消材质草稿后回到 `#62A3CE`。再次选色并应用材质，重启后读回 `#388FB3`。
- 交付包复测两个窗口的明度往返和已保存配色。截图核对主题色罗盘的调色板与明度图标，沿用应用内原 Flutter 图标字体。[Flutter 调色板图标](https://api.flutter.dev/flutter/material/Icons/palette_outlined-constant.html) · [Flutter 明度图标](https://api.flutter.dev/flutter/material/Icons/brightness_6_outlined-constant.html)
- 模拟器首次覆盖安装因存储空间不足失败。核对本机存档后，移除设备临时目录中与存档 SHA-256 相同的重复截图。5555 与 5557 的可用空间分别增加 115,340 KiB 和 119,220 KiB。覆盖安装成功后，两台模拟器均显示原 v155 测试库中的已保存卡片。

## 构建

- 1,574 项 ArkTS 模型及工具测试通过。用例覆盖零明度、非法色值、IME 组合输入、退出后单次提交、主题切换撤销和原设置页焦点恢复。
- 标准包与隔离测试包各核对 166 项源码和配置输入。API 26 标准包包含 ARM64 和 x86_64，两种架构的 Rust 静态库与 v155 构建产物哈希一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,813,666 | `f59725421427d03ee4a8d2e2ee6bfeeac2b0e843c9471d2f46d41645fe6dee2f` |
| x86_64 隔离测试 HAP | 44,335,807 | `74dfc68cf1335317067fd7f156eb39b55cd6ae5ea5f01f242897518cb1ebb097` |

实体设备与正式签名待验证。

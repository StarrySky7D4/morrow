# v203 / dev193 正文输入框焦点样式

2026-12-10 · `0.1.0-hmos-dev.193` · `1000193` · `codex/ArkTsUI` · 基线 `a2d2459f`

## Flutter 对照

正文的 `InputDecoration` 继承主题的启用和聚焦边框、填充及内距。Windows test.58 的主题内距横向为 14、纵向为 15，Material 3 在横向额外加入 4。核对项目所用 `material_ui 1.11.1` 的布局代码，并用 Flutter 3.44 Material 局部渲染复测。聚焦前后，正文距输入框左缘均为 18、距顶缘为 15，计数距右缘为 18。[Flutter 正文输入](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6066-L6082) · [Flutter 输入主题](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L619-L636)

## 鸿蒙实现

正文和标题、实验字段共用 `StyledInputFrame`。主题框绘制启用和焦点状态，正文的 ArkUI `RichEditor` 使用零宽度系统焦点边线。计数放在输入框下方并对齐正文右内缘。宽屏分栏沿用现有布局，窄屏打开预览时隐藏输入控件。新建卡片的待办输入继续使用主题色下划线。[ArkUI 焦点框](https://developer.huawei.com/consumer/cn/doc/harmonyOS-references/ts-universal-attributes-focus/) · [Flutter 待办下划线](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/tip_list_editor.dart#L408-L421)

## 模拟器验证

在 API 26 x86_64 的窄屏 1320 × 2232 和宽屏 3184 × 2232 上对比 dev192 和最终包。两端正文聚焦时均由直角粗框改为主题细圆角，离开焦点后恢复主题普通边线。聚焦和失焦时输入区边界一致。以下像素均来自截图，字形到边缘的距离包含字形自身边距。

| 屏幕 | 聚焦边线上沿的强调色像素厚度 | 正文字形距左缘 | 计数字形距右缘 |
| --- | ---: | ---: | ---: |
| 窄屏 | 6 → 3 px | 6 → 55 px | 56 px |
| 宽屏 | 5 → 2 px | 6 → 52 px | 54 px |

两端均通过 Tab 聚焦、失焦、文首选区收缩和替换输入，预览读回 `fxd line`。宽屏在编辑与预览分栏中保持正文焦点，窄屏可在单列预览与正文间切换。计数读回 `8 / 20000`，窄屏滚动后完整显示。窄屏待办仍显示聚焦下划线，选区接续后输入得到 `axdef`。

为完成宽屏覆盖安装，移除了模拟器上 13 份临时截图副本，共 48,518,715 字节。每份均有 SHA-256 相同的本机副本。原图、布局、像素记录、安装日志和副本清单位于 `hmos/.build/v203-editor-focus/`。

## 构建

1,648 项 ArkTS 模型及工具测试通过。两个包各完成 34 项 API 26 构建任务，逐项核对 174 项应用输入和 410 项原生输入，复用 dev192 的 ARM64 和 x86_64 Rust 静态库。ARM64 真机及正式签名验证待完成。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准包 | 73,624,922 | `9db2e4f4ceeff9472a25d9e126c80636c0485fc8266f2500250ece1e42330357` |
| x86_64 隔离测试包 | 44,251,744 | `50aa54267e15838a206c309ea065ea7fec2e44ff1a05c30b154c9998cc1670f5` |

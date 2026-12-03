# v152 / dev142 软键盘弹起后的编辑器布局

2026-12-04 · `0.1.0-hmos-dev.142` · `1000142` · `codex/ArkTsUI`

## 实现

- Flutter `StudioDialog` 用扣除软键盘区域后的高度约束弹窗。鸿蒙工作台启用 ArkUI 随键盘缩放并避让光标的模式。编辑器沿用 v151 的可滚动正文和底部操作布局，系统键盘弹起或收起时按实际页面高度重新布局。[Flutter 弹窗](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/appearance.dart#L745-L763) · [ArkUI 键盘避让](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-universal-attributes-expand-safe-area.md#setkeyboardavoidmode11)

## 模拟器验证

- API 26 x86_64 窄屏 5555 使用系统输入法。v151 点按正文后，弹窗标题与状态栏重叠，底部操作被键盘覆盖。v152 中键盘上缘为 1,290 px，弹窗下缘为 1,230 px，底部操作完整显示，正文光标可见。
- 在系统键盘上点按中文句号，直接用「保留草稿」退出编辑器。杀进程重开后，从草稿审阅读回带新句号的正文。
- 在长草稿里按系统返回，键盘收起，编辑器恢复高度。再次弹出键盘后直接点「保存灵感」，重启工作台后打开同一卡片并滚到正文第 32 段。第一次复测的隔离包在重启时尝试重新创建已退役的测试草稿，修正测试数据初始化后完成同一路径。
- 宽屏 5557 完成分栏预览开关和保留草稿。宽屏系统输入法弹出首次使用授权界面，软键盘布局验证留待该环境启用后执行。

## 构建

- 1,562 项 ArkTS 模型及工具测试通过。现有页面启动测试覆盖键盘避让模式设置。首轮测试桩缺少这项系统接口，补齐后重跑全套测试。
- API 26 标准及隔离包核对 165 项源码与配置输入。标准包包含 ARM64 和 x86_64，Rust 静态库复用 v151 的构建产物，两个架构的哈希一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,747,491 | `3fcfae898d6a46c68d3845e71ed9c1caa96fd0a775b03c25f537e08ac3bb3c63` |
| x86_64 隔离测试 HAP | 43,511,927 | `9d4f478c2e671360c6f38be47b8ee5a9dbab60fa337d80eb2ecb5d313fe0e498` |
| x86_64 保存复测 HAP | 43,512,522 | `8254c9b3d16695a47fda856f310ad738fa9744f408f8e2cbadd110c38cbed3f3` |

ARM64 真机、不同键盘高度和正式签名待验证。

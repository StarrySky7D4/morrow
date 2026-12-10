# v221 / dev211 设置过渡与焦点交接

2026-12-11 · `0.1.0-hmos-dev.211` · `1000211` · `codex/ArkTsUI`

## Flutter 对照

工作台和设置在同一画布上依次淡出、淡入。透明遮罩在动画期间拦截物理触控，当前可见页面的无障碍属性和可用操作随页面实际切换。到达中点后，ArkUI 在新页面布局完成时将焦点交给设置返回按钮。关闭设置后回到打开它的工作台控件，并核对资料库与原分区。快速反向切换会撤销已经失效的焦点请求。 [Flutter 设置过渡](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/settings_page_transition.dart#L82-L146) · [ArkUI 无障碍属性](https://developer.huawei.com/consumer/en/doc/doccenter-capabilities/arkts-universal-attributes-accessibility/) · [ArkUI 布局后回调](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkts-apis-uicontext-framecallback/)

## 双模拟器验证

隔离采样包将过渡延长至 16 秒。约 2 秒时读取仍在淡出的工作台，约 10.6 至 10.8 秒时读取已开始淡入的设置面板。两端在第一段点击「待核对编辑」原位置，透明遮罩均拦住了点击。

| 设备与版本 | 工作台淡出期间 | 设置淡入期间 | 返回工作台 |
| --- | --- | --- | --- |
| 5555 · 1320 × 2232 · dev210 | 「待核对编辑」被禁用，启动按钮失焦 | 未读到键盘焦点 | 未运行 |
| 5555 · 1320 × 2232 · dev211 | 「待核对编辑」可用，焦点保持在「显示外观设置」 | 焦点为「返回」 | 回到「显示外观设置」 |
| 5557 · 3184 × 2232 · dev211 | 「待核对编辑」可用 | 焦点为「返回」 | 回到「展开完整设置」 |

窄屏用 Enter 打开、用 Esc 返回。宽屏点按侧栏入口和设置返回按钮。两端在常速隔离测试包上都复测了进入设置和恢复原入口焦点。

窄屏安装遇到空间不足 `9568288`，核对 SHA-256 后回收四份已有本机留档的截图副本，`/data` 可用量从 653,864 KiB 变为 660,948 KiB，重试成功。日志和界面树保存在本机 `hmos/.build/v221-settings-focus/`。

## 构建与回归

- 1,682 项 ArkTS 与工具测试通过。新用例核对动画中点前反向、页面切换前后的操作归属，以及快速反向后仅执行当前焦点请求。
- 核对 184 项应用构建输入和 HAP 包名、版本与架构。413 项原生输入与 Git 索引一致，双 ABI 复用 dev210 的 Rust 静态库。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准双 ABI | 74,662,508 | `160fd56b931b4710647b8ef6b5b8b125e962ba85bd456ee1ab7e1ebd10715e58` |
| x86_64 隔离测试包 | 45,100,150 | `7aeb65915b5dd500b87a5a1a901e292813d79f5dec38594e08f325759abb38ff` |

鸿蒙仍按可见页面挂载共用的 NDK 预览。Flutter 的双页离屏保留、读屏器语音和签名 ARM64 真机待验证。

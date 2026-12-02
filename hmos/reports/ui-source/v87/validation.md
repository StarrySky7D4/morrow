# v87 Windows 主题插件

2026-12-02 的调试版为 `0.1.0-hmos-dev.77` / `1000077`。主题入口位于「空间外观」，可从系统文件选择器预览 `.morrowplugin` 的名称与版本，再确认导入或取消。新导入的主题需要单独启用。启用后，概览使用主题题词、配色和插画，原有界面风格继续生效。[Flutter 主题选择](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/theme_plugins/theme_plugin_tile.dart) · [Flutter 概览](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L2399-L2440)

## 源码与包复用

- Rust 继续使用固定版本共享核心的包解码、不可变摘要目录、任务调用和输出校验。主题运行器只执行 ABI 2 主题描述和插画读取，复用已有的 Wasmi，按包预算限制内存与执行步数。应用私有目录用同一份记录保存启用项和每个主题的材质开关，确认时校验导入预览对应的包摘要和列表版本。[Flutter 主题协议](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/theme_plugins/theme_plugin_controller.dart)
- Windows test.58 的原始中秋测试包为 661,049 字节，SHA-256 `b9c8dd591ef88e2d14be4ee7f4b402ff5d6563530618f71cbaf1e4d1b61d9751`。HMOS 导入验证使用相同字节。插画经完整摘要、声明尺寸及系统解码尺寸核对，再交给 ArkUI 绘制。[Windows 原始测试包](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/test/fixtures/plugins/morrow-mid-autumn-1.0.0.morrowplugin) · [Flutter 插画绘制](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/theme_plugins/theme_artwork.dart)

## 构建与回归

- ARM64 与 x86_64 原生库及 API 26 HAP 构建通过。未签名调试包 `dev77-theme-plugins-verified.hap` 为 37,759,572 字节，SHA-256 `383401D8F6D8C25307F66CC59D6C70E25D27A9679007C85C08E35307B5761C03`。
- Rust 主机回归 228 项通过，20 项跳过。ArkUI 源码回归 1,469 项通过。首次构建的对齐枚举已改用 SDK 支持的 `Alignment.End`。首次源码回归遇到编译修正期间的输入变更，同时发现两个依赖原材质分支的断言和测试桩需要同步，重跑使用同一份源码。
- 完整日志和模拟器证据保存在本地 `hmos/.build/v87-workbench-parity/`。

## 设备验证

- TripleFold 使用最新的独立测试包和系统选择器。确认导入后显示「中秋 · 月满庭 / Moonlit Court」，概览仍处于普通状态。单独启用后，概览显示「桂香入庭 · 月满人间」，右侧插画向左渐隐。开启「主题材质与背景」后，结束进程并重新启动，主题和开关均恢复。停用后普通题词重新出现，移除后列表隐藏该主题。
- Pura X View2 在背景修订前的调试包验证了预览、取消、重新选择并确认导入、启用、重启恢复、低透明度插画、停用和移除。最新包窄屏复测时系统选择器提前返回，未再次获得主题预览。两个模拟器均为 API 26 x86_64，主题状态验证使用 `dev.morrow.hmos.themefixture`。
- 首轮截图中题词与颜色已变化，插画区域为空。将图片与透明渐变改为同一 ArkUI Canvas 绘制，并为主题背景渐变设置透明形状填充。TripleFold 最新包的截图确认插画显示，背景没有原先的黑色底层。
- 产品调试包 `dev.morrow.hmos` 在两台模拟器上安装，打开概览和草稿列表。ARM64 实机与正式签名仍待验证。

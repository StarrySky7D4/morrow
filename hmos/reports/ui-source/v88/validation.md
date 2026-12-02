# v88 转换插件管理

2026-12-02 的调试版为 `0.1.0-hmos-dev.78` / `1000078`。「空间外观」进入「插件管理」后，可以从系统选择器读取 `.morrowplugin` 或 `.mplugin`，预览名称、版本、摘要和转换声明。确认后，新插件处于停用状态。启用后可选择转换处理器，输入文本或选择一个文件，查看带字节数的文本或十六进制结果。[Flutter 插件设置](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/plugin_settings_page.dart) · [Flutter 转换工具](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/plugin_library.dart#L958-L1042)

## Rust 复用

- 使用共享包目录和版本注册表维护所选版本。确认导入绑定预览摘要与列表版本，启用和移除也核对同一包身份。工作台主题继续沿用已有记录及其单主题选择规则。
- 主题和外置转换共用 Wasmi 执行器。每次运行使用独立实例，按包声明限制内存和执行步数，直接校验原始任务输出。纯转换支持输入与输出各最多 64 KiB，包声明可设置更小额度。动态表单、工作台对象授权和服务任务仍待对齐。[任务调用参考](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/plugin_runtime/tests/transforms.rs)
- Windows 随附的 Rust、C 和 C++ 转换包原样纳入回归。测试覆盖取消或读取预览时保留原目录状态、拒绝过期版本和错误摘要、停用时拒绝执行、启用后返回精确文本与二进制字节、重启保留启用状态及移除。另核对分页版本与既有主题包的路由。[Windows 兼容包](https://github.com/StarrySky7D4/morrow/tree/41a18252914195b0456efc8b74809bdb21ae7eea/sdk/compat/guest-v1-rc1)

## 构建和回归

- Rust 主机回归 230 项通过，20 项跳过。ARM64 和 x86_64 原生库及 API 26 未签名调试包构建通过。`dev78-plugin-tools.hap` 为 37,936,476 字节，SHA-256 `7FC62195E3F3CBB569DFF317319C4980155D640A410868CF96E8F72980AC841B`。
- 首轮 ArkUI 回归有一条断言仍要求所有设置子页显示外观保存状态。更新断言后，1,469 项通过。构建和模拟器日志在本地 `hmos/.build/v88-plugin-tools/`。

## 模拟器验证

- Pura X View2 和 TripleFold 使用 `dev.morrow.hmos.pluginfixture` 独立包和系统选择器导入 Windows 原版 Rust 转换包。TripleFold 取消预览后列表保持为空。两台均确认导入后默认停用，手动启用后，三字节文件 `00 ff 42` 经 `bytes.reverse` 显示 `42 ff 00`。结束进程并重启后读回启用状态，停用后收起转换入口，移除后列表去除该包。
- Pura X View2 输入 `abc`，收起软键盘后运行，页面显示 `cba`。TripleFold 的文本输入触发系统输入法的首次隐私提示，取消后继续完成文件验证。
- Pura X View2 从新设置页选取并确认导入原版中秋主题包，启用后显示概览题词和淡化插画。实际截图确认主题背景正常绘制，补齐 dev.77 窄屏未完成的选取复测。
- 两台均为 API 26 x86_64。产品包安装并打开概览和草稿列表。ARM64 实机和正式签名仍待验证。

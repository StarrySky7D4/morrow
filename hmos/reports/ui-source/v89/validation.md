# v89 标准插件表单

2026-12-02 的调试版为 `0.1.0-hmos-dev.79` / `1000079`。符合 Windows `ui.form` 和 `ui.edit` 声明的插件在启用后可以打开表单。ArkUI 支持列、可换行的行、文字、按钮、文本框和开关。标准表单与原有转换工具使用各自的入口。[Windows 插件管理](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/plugin_library.dart#L904-L949) · [Flutter 表单布局](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/packages/morrow_plugin_ui/lib/morrow_plugin_ui.dart)

## Rust 复用

- 标准表单复用共享 Rust UI v1 文档和会话校验，并使用既有 Wasmi 执行器。文档代次、修订和事件序号由宿主核对。插件拒绝已受理的事件时保留原文档并确认该事件的序号。关闭、停用和切换版本会撤销相应表单，迟到的关闭不会撤销新的表单。[Windows 会话](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/plugin_runtime/src/inline_ui.rs)
- 同一时间发送一个事件。等待回执时继续接收文字输入，每个字段只保留待发送的最新编辑。按钮和开关在等待时禁用。传输中断后保留本地输入，已发和排队事件均停止自动发送。动态表单使用纯任务接口，工作台对象授权和平台服务仍待对齐。[Flutter 回执控制](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/packages/morrow_plugin_ui/lib/online.dart)

## 构建和回归

- Rust 主机回归 231 项通过，20 项跳过。Windows 原版 Rust、C 和 C++ 表单包通过导入、启用、文字更新、事件拒绝、旧事件拦截和停用撤销核对。[原版兼容包](https://github.com/StarrySky7D4/morrow/tree/41a18252914195b0456efc8b74809bdb21ae7eea/sdk/compat/guest-v1-rc1)
- ArkUI 与工具回归 1,472 项通过。新增用例核对编辑排队、来回执时保留最新输入、中断时禁止重发，以及打开期间关闭后释放正确的表单。
- ARM64 和 x86_64 原生库及 API 26 HAP 构建通过。未签名调试包 `dev79-plugin-forms-final.hap` 为 38,102,601 字节，SHA-256 `AACA2F3A666B6229E7FBD3206F23E04BF3847D3BB347A1725E41F59444BCE300`。日志及截图位于本地 `hmos/.build/v89-plugin-forms/`。

## 模拟器验证

- Pura X View2 和 TripleFold 的独立验证包 `dev.morrow.hmos.formfixture` 从系统选择器导入 Windows 原版 Rust 表单包，确认导入后默认停用，启用后显示表单。Pura X View2 实际输入 `Form79`，收起键盘后仍显示插件回显。原版包拒绝「应用」时，两台均显示插件原始提示，并可关闭、重新打开和停用表单。
- 独立交互测试包验证开关、按钮的成功回执与宽度变化。测试包使用相同 SDK 和表单协议，SHA-256 `03C8DE7ACA5FA2588475FEBDE27273D3F4E3AE0F2C7D8889384C664E1F51120E`。截图复核发现行内按钮居中，已按 Flutter 对齐方式调整。最终包复验中，窄屏按钮换行并对齐表单起始边，宽屏按钮对齐第二列起始边。两台均收到开关和按钮回执。重启后保留启用状态，表单可重新打开。
- 调整按钮对齐前的同版候选同时回归了既有转换和主题入口。Pura X View2 通过原版转换包将 `abc` 转成 `cba`，TripleFold 导入并启用原版中秋主题，概览显示插画。
- 最终产品包 `dev.morrow.hmos` 在两台 API 26 x86_64 模拟器上安装并打开概览和草稿列表。ARM64 实机运行和正式签名仍待验证。

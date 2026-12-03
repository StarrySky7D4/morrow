# v120 / dev110 Codex 会话模型选择

2026-12-03 · `0.1.0-hmos-dev.110` · `1000110` · `codex/ArkTsUI`

## 实现

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。从输入栏打开模型选择器，可以复用当前 API 地址下已保存的模型或手动输入 ID。每个会话分别保存所选模型，旧会话继续读取连接默认模型。[Flutter 模型选择器](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_model_picker.dart)
- 对允许 `GET` 的已批准 API 端点，打开选择器时从同一路径前缀下的 `/models` 加载模型。加载失败时可重试或继续手动选择，关闭弹层会取消仍在运行的查询。发送确认和请求使用当前会话选择的模型。查询和发送沿用原 Rust 插件许可、请求预算和执行回执。[模型列表协议](https://developers.openai.com/api/reference/resources/models/methods/list) · [ArkUI 弹层](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/arkts-common-components-custom-dialog/)

## 验证

- dev109 在 5555 的 Codex 输入栏未显示模型选择入口。dev110 标准调试包在 5557 安装并打开总览和草稿弹层。
- dev110 隔离包在 5557 的宽屏右栏显示模型选择入口。在 5555 为仅批准 `POST` 的本地端点手动选择模型，重启后分别读回两个会话的手动模型和连接默认模型。测试服务在此阶段未收到模型列表请求。
- 为同一测试端点批准 `GET` 后，已有的会话选择仍可读回。关闭选择器时，本地服务观察到正在等待的 `GET /tenant/v1/models` 连接结束。格式有误的响应显示重试入口，并保留已保存的模型。重试后只显示去重且格式有效的模型 ID。
- 两个会话各自选择不同的模型并重启，在发送确认中核对各自的模型 ID。本地服务收到两次 `POST /tenant/v1/chat/completions`，分别验证请求体使用 `fixture-balanced` 和 `fixture-fast`，回答均回到原会话。测试路由和临时服务已关闭。
- ArkTS 界面与工具测试 1,509 项通过，覆盖模型列表解析、会话及端点范围、旧会话兼容、取消和不确定提交的回执找回。
- API 26 标准调试包为 71,668,818 字节，SHA-256 为 `c07b3ca7fd7fc32feeeb93711853ab10810d45fdf40342e26ef0bac3887a0a00`。隔离包为 71,668,884 字节，SHA-256 为 `53dbdd4741ee08ffa076bf1877699f668356636b932f74364b71432fce08be36`。两份包各核对 157 项构建输入，ARM64 和 x86_64 Rust 静态库摘要与 dev109 一致。

保留首次窄屏脚本因保存提示移出视窗而中止、以及宽屏脚本选错测试包的日志。复测为窄屏按已保存的端点和批准方法核验，为宽屏使用正确的隔离包。

本次模型选择面向已配置的 API 连接。Windows 的本机 Codex 登录流程仍待移植，实体设备和真实模型服务仍待验证。

# v121 / dev111 Codex 模型连接

2026-12-03 · `0.1.0-hmos-dev.111` · `1000111` · `codex/ArkTsUI`

## 实现

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。在 Codex 中打开「模型连接」，选择已经批准的端点，或输入服务基础地址、完整地址、模型名和可选 API Key。完整地址可识别 Responses 或 Chat Completions 的后缀。旧版保存的自定义路径可以按原路径使用。[Flutter 连接弹窗](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_connection_dialog.dart) · [Flutter 地址解析](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_connection.dart)
- 新批准在保存前展示完整地址、模型、允许的方法及期限。使用原版 Windows Rust HTTP 转发包 `org.example.morrow.http-forward` `0.1.0`，SHA-256 为 `91bb36d60896870932787b6f00ef05b90c5920317f3cb105bd91d241847b7139`，与 v94 导入验证所用的包一致。插件声明、批准及端点继续由原 Rust 后端校验。[原版转发插件](https://github.com/StarrySky7D4/morrow/tree/fb901c5beeb2024ca0d0773667f943fe42e7c386/plugins/http_forward)
- API Key 由鸿蒙系统密钥库保护。会话连接保存端点引用、版本、模型及路径。复用旧批准时保留原有范围和凭据。新批准结果未确认时先按原范围查询回执，确认拒绝时撤销本次创建的凭据。

## 验证

- ArkTS 界面与工具测试 1,514 项通过，覆盖服务地址和接口格式推断、原路径兼容、已有连接沿用、凭据保存、批准回执找回及拒绝回退。
- 最终新装隔离包在 5555 通过公网 HTTP 地址拒绝、取消批准、输入完整接口地址后自动选择格式，以及批准带 API Key 的本地连接。取消和保存阶段，本地服务收到零请求。原会话未发送的草稿保留。
- 重启后读回端点和默认模型，修改已有连接的来源会要求重新批准。沿用原连接后打开模型选择器并发送问题。本地服务收到 `GET /tenant/v1/models` 和 `POST /tenant/v1/chat/completions`，分别核对受保护的认证头及发送时选定的模型。回答显示在原会话，测试服务和路由已关闭。
- 5555 的 dev110 基线使用旧版行内连接表单。dev111 升级隔离包打开相同会话，读回原端点和格式，保存后继续显示该会话原先选定的模型。
- 5557 使用最终隔离包从宽屏右栏打开模型连接。界面显示地址、接口格式、模型、密钥输入和保存按钮，已有批准选择框按端点列表显示。最终标准包安装后打开总览和草稿弹层。
- API 26 最终标准调试包为 71,766,194 字节，SHA-256 为 `18487e5d6964e9a3c68a38b6f5358e36c28e1812f24ee2d8e72a124e0cb0d1d1`。新装和升级隔离包的 SHA-256 分别为 `8f2e28d2c710769a23e4ecb04b5ce506bb21672081cfd4e3b140cfc0b616039e` 和 `e97c4a33740c36cd0c9927022f6fe608991a636a48a307b8d5735a4da44112d3`。逐项核对了各包的 160 项构建输入、两种架构的 Rust 静态库及 HAP 内的 Windows 转发插件摘要。

首轮隔离包沿用了旧的测试包名，导致新装身份检查中止。改用独立包名后复测。宽屏首版的空选择框按 Flutter 的端点列表条件修正。

Windows 本机 Codex 登录仍待移植，实体设备和真实模型服务仍待验证。

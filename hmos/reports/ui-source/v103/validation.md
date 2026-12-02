# v103 / dev93 OAuth 账号授权

2026-12-03 · `0.1.0-hmos-dev.93` · `1000093` · `codex/ArkTsUI`

## Windows 参照与鸿蒙接入

- 对照 Windows test.58 提交 `fb901c5beeb2024ca0d0773667f943fe42e7c386` 的 `workbench_host/src/oauth_accounts.rs` 和 `workbench_host/src/oauth_accounts/accounts.rs`，复用授权码流程、PKCE S256、`state` 和签发方校验、令牌 protobuf 格式及刷新事务。
- 从「网络与文件访问」打开「OAuth 账号」，选择插件并复核服务、授权端点、换取令牌的端点、资源来源、客户端 ID 和权限范围。系统浏览器完成授权，再通过随机端口上的 IPv4 loopback 回调返回授权码。应用在切换到浏览器时申请短时挂起延迟。[RFC 8252](https://www.rfc-editor.org/rfc/rfc8252) · [鸿蒙短时任务接口](https://developer.huawei.com/consumer/cn/doc/harmonyOS-references/js-apis-resourceschedule-backgroundtaskmanager/)
- Rust 使用应用的 HUKS 密钥保护本地凭据。批准与账号绑定到资料库、插件摘要和服务。启用 HTTP 和凭据权限后，只有匹配资源来源且令牌有效的端点才能使用该账号。受信任的 HTTP 转发器填充授权头。退出关闭本地凭据，刷新结果写回前校验凭据版本。

## 验证

- 两项 OAuth Rust 测试使用合成签发方和实际 loopback 连接。覆盖签发方不匹配时拒绝换取令牌、PKCE、重启读回、资源来源校验、单次刷新、刷新后令牌轮换、退出后拒绝旧结果，以及取消后停止授权。
- Rust 宿主库 248 项通过、20 项忽略。核心插件注册表 2 项通过。ArkTS 界面与工具 1478 项通过。额外执行的全目标 `cargo check --tests` 在既有附件检查程序访问私有字段 `Engine.workspace_mode` 时报 `E0616`。
- ARM64 与 x86_64 原生库构建通过。API 26 未签名调试 HAP 为 46,350,085 字节，包名 `dev.morrow.hmos`，SHA-256 `a819702792b3f8cf2603617dfe3109ec861a25293f42b20de55dfc1a4ae602d3`。
- Pura X View2 和 TripleFold 的 x86_64 模拟器均安装了该 HAP，读回版本号 `1000093`，打开了概览、草稿和「OAuth 账号」面板。系统浏览器授权链路、公网 OAuth 服务登录、ARM64 真机和正式签名待验证。

# v106 / dev96 服务运行与 HTTPS

2026-12-03 · `0.1.0-hmos-dev.96` · `1000096` · `codex/ArkTsUI`

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386` 的 `lib/plugins/service_run_manager.dart` 与 `workbench_host/src/service_tasks.rs`。复用 `network_node/src/server.rs` 的监听、认证、请求限制与 TLS，以及 `plugin_runtime/src/service_history.rs` 的请求准备、唯一派发、重放和只读查询。
- 运行前核对插件、配置与发布审批的确切身份和修订。监听线程将通过认证的请求交给现有库所有者串行执行。绑定状态来自真实监听结果，停止等待监听器退出。撤销审批、令牌或相关插件权限会结束监听。
- HTTP 使用已审批的本机回环地址。HTTPS 从系统选择器读取证书和私钥，使用证书时间范围限制当次运行。私钥保留在原生 TLS 运行对象内。已保存的配置需在前台明确启动。

## 验证

- 从固定 Windows 参照原样构建 `sdk/examples/rust-service` 的 echo guest，分开装包。Wasm SHA-256 `877af65d4277944da62cb49617a3be15fb4cd43c1e4b95177938ae6552156387`，插件 SHA-256 `ef9b71e1036b84143814061e7c4c0429b83ae7ebe410490a01d78b1cbfae7566`。
- Windows 宿主集成用该 guest 请求实际 HTTP 和 HTTPS 监听。覆盖无令牌拒绝、缺失结果查询、正常响应、相同键重放、不同正文冲突、停用令牌关闭监听、重启后读取原结果和退出后不能连接原端口。HTTPS 客户端信任本轮合成证书。
- Rust 宿主库默认套件 249 项通过、21 项忽略。另行运行上述真实 guest 集成测试 1 项通过。ArkTS 界面与工具 1478 项通过。
- API 26 未签名调试 HAP `dev.morrow.hmos` 含 ARM64 与 x86_64 原生库，49,307,369 字节，SHA-256 `cfc44fdbe2fe1c49aeadae72fb8a9f39208c96d1408cc0ecdb55727b09a84573`。隔离包 `dev.morrow.hmos.servicerunfixture` 使用同份 Rust 与 ArkUI 源码，SHA-256 `39f1c63e9c4f9957f8b469f1ef178561aca34ecf77ef6c98ebc6a0f3c8ca76e7`。
- TripleFold 模拟器安装正式包，打开工作台、草稿和服务运行页。Pura X View2 模拟器的隔离包已导入并启用原版 echo 插件，保存插件权限、访问令牌、服务配置和 TLS 发布审批。选择两份 PEM 后私钥配对未确认，启动按钮仍为禁用，模拟器 HTTPS 请求与停止流程待验证。

服务出站资源选择、受保护的服务端身份、后台运行资格、非回环设备访问和 ARM64 真机待验证或迁移。

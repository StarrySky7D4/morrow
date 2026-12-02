# v96 HTTP 流式预览

2026-12-03 的调试版为 `0.1.0-hmos-dev.86` / `1000086`。对照 Windows test.58 源码 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。设置页在 HTTP 任务运行中显示 SSE 文本预览，完成后继续使用明确读取结果的操作。 [Windows HTTP 任务](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/workbench_host/src/http_tasks.rs) · [Windows 流式传输](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/network_node/src/managed_http.rs)

## 源码与交互

- 和 Windows 一样，只有带 `Accept: text/event-stream` 的 POST 可预览。响应需要返回成功状态和 `text/event-stream`。显示时只读取同一任务已收到的片段，按照原始字节偏移核对，连续解码 UTF-8。
- 保留最多 64 KiB 响应前缀，每次状态查询最多读取 16 KiB。窗口显示近期文本。完成、取消、端点失效或离开面板时清除预览。
- 完整响应仍由原版插件通过共享 I/O 帧交付。查询预览沿用状态读取，服务端请求由用户确认后发出。

## 模拟器验证

- 两台 API 26 x86_64 模拟器均使用 dev.84 导入的原版 Windows 转发插件，包 SHA-256 为 `91BB36D60896870932787B6F00EF05B90C5920317F3CB105BD91D241847B7139`。隔离验证包预填本机 HTTPS 请求输入。服务端各记录一次确认后的 POST，并核对方法、路径、请求头和中文正文。
- 两台均在请求完成前显示首段与更新后的响应。服务端刻意拆开了「流」字的 UTF-8 字节，两台均完整显示「流预览」，随后读取 HTTP 200 与完整正文。状态查询和预览读取期间，服务端请求计数保持为一。
- 宽屏通过系统选择器导入 DER 信任根。窄屏首次使用无信任根的政策，测试服务端记录 `ERR_SSL_TLSV1_ALERT_UNKNOWN_CA` 和零条 HTTP 请求。两次自动操作系统选择器均未观察到证书回执，改用独立包预填同一信任根，在原批准条目中确认替换后通过 HTTPS 流式请求。预填包的双架构原生库排除 ELF 构建标识后与产品包一致，产品包未包含测试证书或地址。
- 两台停用测试端点并撤销测试插件权限后安装最终产品调试包，启动概览、草稿并打开 HTTP 任务面板。证据覆盖本机 HTTPS，公网 HTTPS、ARM64 真机、正式签名和受保护 HTTP 凭据仍待验证或实现。

## 构建与回归

- 240 项 Rust 主机回归通过，20 项跳过。新增覆盖 SSE 请求条件、保留原始跨分段字节、重复读取与前缀边界。ArkUI 与工具回归 1,478 项通过。
- ARM64 与 x86_64 原生库、API 26 产品调试包构建通过。最终产品包 `dev86-http-stream.hap` 为 44,599,061 字节，SHA-256 `7CCBB8975D84CE22A6C91AFA7AD9725278B7E3D1CB6991BB0283CDE572667120`。产品和验证包的双架构原生库排除 ELF 构建标识后逐字节一致。共享 Rust 源码和依赖锁文件与 dev.85 一致。
- 调试包、日志和设备快照保存在本地 `hmos/.build/v96-http-stream/`。

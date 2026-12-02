# v98 / dev88 文件读取与校验

2026-12-03 · `0.1.0-hmos-dev.88` · `1000088` · `codex/ArkTsUI`

## Windows 参照

版本为 test.58，提交 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。表单与状态参照 `lib/plugins/file_task_manager.dart` 和 `lib/plugins/file_task_session.dart`，文件读取与确认结束参照 `workbench_host/src/file_tasks.rs`、`plugin_runtime/src/file_io.rs` 和 `plugin_runtime/src/io_jobs/file_commands.rs`。实际验证插件使用该提交的 `sdk/examples/rust-io/src/lib.rs` 原样编译，按 `file-read` 声明打包。Wasm SHA-256 为 `9beac462b020c0575080d1962ca3d2ae565162bc00362542c8179bd80abdac4b`，插件包 SHA-256 为 `c7d292b9e793315c98e89bbdc4e83def57f6a5d11710adda8cc1490e839f51b3`。

## 实现

- 「设置 → 网络与文件访问 → 文件读取与校验」提供处理器、系统文件选择器、字节上限、期限、刷新、取消及确认结束。成功结果包含进度、可复制的 SHA-256 和前 64 字节十六进制预览。短历史保存校验摘要。
- ArkUI 只将用户明确选取的只读句柄交给 NDK，Rust 后台线程捕获文件字节并计算摘要。每次 Read 或 Finish 都经既有 Wasmi 运行器和共享 I/O v1 帧处理。插件只获得本次任务的临时引用。校验同时核对原始请求、宿主回执、偏移、长度、EOF、完整摘要和 Finish。
- 提交校验插件 ID、摘要、注册表修订、启用状态、处理器和 `file-read` 批准。文件与 HTTP 任务共用执行席位，等待原任务退出并确认后释放。重复提交须核对原身份，撤权、停用和替换会使本次文件授权失效。结果和短历史保存在应用当前进程中。

## 构建与测试

- ARM64、x86_64 原生库和 API 26 调试 HAP 构建通过。产品包 `dev88-file-verification.hap` 为 44,910,711 字节，SHA-256 `855f6c183c1e17f4ab88a75df7ab3fe8ae175b58f2e50d9e4ec7abfab4e8941c`。隔离验证包仅改应用包名，双架构原生库排除 ELF 构建标识后逐字节一致。
- Rust 宿主回归 243 通过、20 忽略。首轮 HTTP 插件错误码回归失败，恢复原错误码后全量重跑通过。界面与工具回归 1478 通过。
- Rust 宿主使用上述真实 SDK 插件验证分块读取和结束。受控用例覆盖缺少句柄、未批准、过期目录修订、错误处理器、HTTP 席位互斥、重复身份、超出字节上限、空文件、撤销后摘要与预览收回、取消后等待后台退出。

## 设备验证

- TripleFold API 26 x86_64 模拟器通过系统选择器选中 151,335 字节样本。真实 SDK 插件完成三块读取和 Finish，进度、SHA-256 `1b8351027785d8040eee9aae1be49a6e10613b02ea4994597fe2acf20c58cad3` 和前 64 字节与独立计算一致。确认结束后可选取下一个文件。
- 同一模拟器对 262,145 字节样本应用默认 262,144 字节上限，界面展示「已达到限额」。空文件显示 `0 / 0 B` 并通过校验。设备端复查三个源文件的 SHA-256 均与上传时一致。
- Pura X View2 API 26 x86_64 模拟器完成插件导入与授权。普通文件选择在点选后未返回文件，其中一次复现记录到系统 `FilePickerUIExtAbility` 进程 `SIGSEGV`。原选择器对 `.txt` 和 `.bin` 的复测仍缺返回结果。省略选择参数的隔离试验也未返回文件。文档所列通配筛选在两套模拟器镜像上只显示目录，交付包沿用无后缀筛选的系统选择器。[华为文件选择文档](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/select-user-file/)
- 两台模拟器均安装最终产品包并打开概览、草稿及「文件读取与校验」面板。读取插件与样本通过隔离验证包测试。

Pura X View2 的文件读取闭环、ARM64 真机运行和正式签名待验证。目录浏览、文件变更与服务宿主仍待迁移。

本地留存目录 `hmos/.build/v98-file-tasks`，包含最终调试包、构建日志、系统选择器、结果截图和测试记录。

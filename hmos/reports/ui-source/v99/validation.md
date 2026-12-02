# v99 / dev89 目录读取

2026-12-03 · `0.1.0-hmos-dev.89` · `1000089` · `codex/ArkTsUI`

## Windows 参照与复用

- 参照 Windows test.58 提交 `fb901c5beeb2024ca0d0773667f943fe42e7c386` 的 `lib/plugins/directory_task_manager.dart`、`workbench_host/src/directory_tasks.rs` 和 `plugin_runtime/src/io_jobs/directory_commands/guest.rs`。目录选择、处理器、条目及元数据上限、期限、取消和确认结束沿用该流程。
- `hmos/shared/extensions` 复用 `fs-directory-v1` 和 `fs-directory-request-v1` 的原始协议、状态校验和 Rust 源码。逐文件核对冻结参照。验证插件来自同一提交的 Rust SDK guest，Wasm SHA-256 `9a5498079036031fa9425a3f5a1459579bf7d9ae160bf25256da659fed0f8802`，插件包 SHA-256 `22f1f6355f00fb674625a2512c7545eb0ad37c448dad319b1eeb0c6adc644315`。
- ArkUI 将系统选中的只读目录描述符交给 Rust。后台基于该描述符捕获直属条目的名称、类型与逻辑长度，按最多 32 条分页。Wasmi 运行 `morrow_fs_directory_v1.call`，按原会话检查 nonce、连续页号、游标、预算和末次回执。任务绑定当前包摘要、修订、处理器和 FileList 权限，与文件校验及 HTTP 任务互斥。[华为文件选择文档](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/select-user-file/)

## 验证

- ARM64、x86_64 原生库及 API 26 调试 HAP 构建通过。产品包 `dev89-directory-read.hap` 为 45,176,237 字节，SHA-256 `07a2ef998ff41a7b8f1e1970a83213ec39939d129fd7d71cad4a48b4c6660b1e`。隔离验证包仅改应用包名，双架构原生库去除 ELF 构建标识后字节相同。
- Rust 宿主回归 243 通过、20 忽略。两套目录协议单测分别为 13 与 12 通过。界面与工具回归 1478 通过。
- Pura X View2 和 TripleFold 的 API 26 x86_64 模拟器均完成插件导入、启用和独立 FileList 批准。未批准时目录选择不可用。两台使用系统选择器的多选确认交付同一个目录，真实 SDK 插件分三页读取 71 个直属条目，共 11,072 字节元数据。计数对应直属的 70 个文件和 1 个子文件夹。确认结束后可再次选择目录。
- 正向验收在只有一个候选文件夹的试验父目录中进入选择器的「多选」，再「全选」与确认。当前模拟器镜像中直接点选单个目录会进入目录。宽屏试用额外的多选文件夹参数与列表视图仍未取得目标选择。窄屏的普通文件选择也仍待复验。设备截图与原始操作记录保存在 `hmos/.build/v99-picker`。
- 两台模拟器均安装最终产品包并打开概览、草稿及「目录读取」面板。目录 SDK 与样本通过隔离验证包运行。
- TripleFold 用原文件 SDK 插件复验 151,335 字节文件，SHA-256 和前 64 字节预览均与独立计算一致。相同文件插件的宿主回归复验了批准、修订、原身份核对、空文件、额度、撤权和取消。

目录监听、文件变更、ARM64 真机运行与正式签名待完成或验证。

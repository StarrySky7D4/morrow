# v100 / dev90 插件卡片任务

2026-12-03 · `0.1.0-hmos-dev.90` · `1000090` · `codex/ArkTsUI`

## Windows 参照与 Rust 复用

- 参照 Windows test.58 提交 `fb901c5beeb2024ca0d0773667f943fe42e7c386` 的 `lib/plugins/plugin_library.dart`、`plugin_content_dialog.dart`、`plugin_content_task.dart` 和 `workbench_host/src/plugin_content.rs`。插件管理里的「卡片任务」按已批准权限提供创建、编辑、读取、操作查询。独立复核窗展示插件包摘要、卡片标识和完整请求，回执显示修订号、操作 ID 和事件 ID。
- 复用共享 Rust Workbench 的 `Command`、`Invocation`、内容库和事务回执。已有 Wasmi 交换只接受复核时的命令字节，并在执行后核对回包。取消会丢弃待执行命令。确认需匹配同一插件摘要、登记修订和复核凭据。
- 创建沿用 Windows 的插件内容格式 v1，默认类型为 `org.morrow.sdk.text`。通用内容通过卡片任务按 ID 访问。工作台的 `idea` v2 内容由结构化编辑器和已有卡片任务处理。

## 验证

- Rust 宿主回归 244 通过、20 忽略。使用与 Windows 测试一致的 Rust、C、C++ 三个插件包，验证无权限拒绝、取消、登记修订变化、确认时替换请求、重复确认、创建与完整编辑、旧修订拒绝、读取 UTF-8 正文和跨卡片回执隔离。重开数据库后复验正文与两个提交回执。
- ARM64 和 x86_64 Rust 原生库构建通过。初次 DevEco 构建发现 ArkUI 对话框字段命名冲突和必需的控制器字段，修正后 API 26 调试包构建通过。
- 界面与工具回归 1478 通过。产品包 `dev90-card-content.hap` 为 45,386,262 字节，SHA-256 `fda4a3ad536cd34700ce9d14d3acda5591a1d6a1ee2991cde027ce34e6e5825d`。隔离包仅替换应用包名。两个 HAP 的 ARM64、x86_64 原生库去除 ELF 构建标识后字节一致。
- Pura X View2 和 TripleFold 的 API 26、x86_64 模拟器分别使用原样 Rust、C++ SDK 插件。最终隔离包验证了取消保留表单、查询取消操作无提交、创建修订 1、编辑修订 2、分段读取正文，以及重启后查询同一回执并读回编辑结果。TripleFold 通过键盘导航填写字段。
- 两台模拟器均安装最终产品包并打开概览、草稿和目录读取面板。
- 首轮复核返回曾丢失输入，较快的编辑或读取结果也曾留在上一条回执。将输入改为双向绑定并让结果文字直接随当前结果更新后，两种布局均复验通过。原始回执、界面快照与构建记录保存在 `hmos/.build/v100-card-content`。

正式签名和 ARM64 真机运行待验证。目录监听、文件变更、OAuth 凭据与平台服务宿主仍待迁移。

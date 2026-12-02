# v93 插件正文编辑

2026-12-02 的调试版为 `0.1.0-hmos-dev.83` / `1000083`。HMOS 在「卡片详情 → 插件任务 → 转换正文」提供 Windows SDK 编辑提案的用户入口。先确认插件读取当前卡片正文，再核对原文和转换结果，选择取消或替换。预览沿用卡片详情的材质，窄屏上下排列，宽屏左右并排。 [Windows 宿主提案](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/plugin_runtime/src/proposal.rs) · [Windows 原版依赖验证](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/plugin_runtime/examples/qualify_dynamic_dependency.rs)

## Rust 执行与确认

- 转换入口要求同一插件版本同时获准读取和编辑卡片内容。Rust 按选定卡片签发读取授权，将正文交给已声明的转换器。已有依赖执行逻辑负责解析绑定、执行 Wasm 和核对任务结果。Rust 验证输出是可写入正文的 UTF-8 文本，并沿用编辑器的正文长度和卡片体积限制。
- 暂存提案绑定插件摘要、注册表版本、转换器、卡片完整原始记录和固定操作标识。确认时核对这份提案，通过 `VersionedContentChange` 提交同一结果。核心事务保留标题、待办身份、附件和未识别字段。卡片更新或注册表改动会使旧提案失效。
- 取消会丢弃当前预览。已提交的操作记录由工作台保存。提交响应中断时，本次会话可按原操作核对回执。再次执行明确发送原请求。

## 模拟器验证

- Pura X View2 和 TripleFold 使用升级到本版的独立验证应用 `dev.morrow.hmos.approvalfixture`。两台复用上版经系统选择器导入的原版 Rust 调用方和依赖包。验证应用仅额外通过正常工作台请求创建两张测试卡片。
- 两台均验证仅批准编辑时入口不可用，增加读取权限后可预览 `abc` 和 `A[B:CBA]`。窄屏上下排列，宽屏并排。取消后原文仍为 `abc`。重新生成并确认替换后显示操作回执。重启读回 `A[B:CBA]`、原待办和另一张卡片的 `def`。
- 窄屏首次驱动只检查概览当前可视区，停在查找测试卡片，退出码为 `1`。驱动补充滚动后，两台完成上述流程。截图、布局和操作日志位于本地 `hmos/.build/v93-plugin-edit-proposals/`。
- 最终 `dev.morrow.hmos` 调试包在两台 API 26 x86_64 模拟器上安装并打开概览和草稿列表。两种架构的验证包与产品包 `libmorrow.so` 在排除 ELF 构建标识后逐字节一致。ARM64 真机运行与正式签名待验。

## 构建与回归

- 237 项 Rust 主机测试通过，20 项跳过。三种语言的原版调用方与原版依赖包均通过预览、取消、过期提案、提交和重启回执检查。用例核对附件、待办及未知字段，并验证无效 UTF-8 和已删除卡片的拒绝。首次定向用例因夹具重置单调时钟退出 `101`，改用与生产会话一致的时钟后通过。`hmos/shared/` 内容与 dev.82 一致。 [原版 SDK 摘要清单](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/sdk/compat/guest-v1-rc1/SHA256SUMS)
- ArkUI 与工具回归 1,476 项通过，覆盖预览与提交绑定、取消、过期响应和中断后的回执核对。
- ARM64、x86_64 原生库和 API 26 调试 HAP 构建通过。未签名包 `dev83-plugin-edit-proposals.hap` 为 38,554,341 字节，SHA-256 `B37B2C4E27CF08B978A4E59A102795203755766FDAA675F03ED8A5E4685E6588`。

卡片创建和完整编辑的 SDK 任务、HTTP 与其他平台服务宿主仍待迁移。

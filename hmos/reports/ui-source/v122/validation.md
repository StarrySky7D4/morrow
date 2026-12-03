# v122 / dev112 Codex 会话历史与生成期间切换

2026-12-03 · `0.1.0-hmos-dev.112` · `1000112` · `codex/ArkTsUI`

## 实现

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。会话元数据和每轮问答各自保存。旧版会话文件在首次写入时迁移，索引替换成功后生效。保存失败时继续读出上次确认的索引，删除会话后回收已移除记录。[Flutter 会话状态](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_sessions.dart) · [Windows 会话文件](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_session_files_native.dart)
- 生成开始后会话可以切换或新建，草稿各自保存。正在生成的会话在列表中显示省略号，停止按钮与原会话关联。回复收到首段即保存，后续更新至少间隔 500 毫秒。应用中断后展示最近保存的部分及上次发送待确认的状态。请求沿用 Rust HTTP 转发插件和已有端点批准。[Flutter 会话界面](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_assist_card.dart)

## 验证

- 5555 用 dev111 保存的 16 个会话、18 轮问答迁移到 dev112。逐项比较连接、会话元数据、模型选择、卡片引用、草稿和问答内容。迁移前的旧文件 SHA-256 为 `be6144bba21e18360418204c7586fd381fb8abdbfc323a4c577905805bfb053d`。
- 5555 用本地 Chat Completions 服务开始生成后切到另一会话。另一会话可以编辑草稿，原会话的后续片段继续单独写入。回到原会话显示完整回复，另一会话的草稿保留。本地服务只收到一次该问题的请求，已有历史记录的文件引用保持一致。
- 第二轮在确认部分回复已落盘后强制结束应用。本地服务观察到连接提前关闭。重启后显示相同文字及「上次发送结果未确认」，切换会话后再次读回已中断状态。两轮各发送一次请求，测试路由和服务已关闭。
- ArkTS 界面与工具测试通过 1,518 项，覆盖迁移失败后重试、损坏索引、过期界面写入、草稿及流式检查点独立更新、删除和残留文件回收。
- 5557 的隔离包打开宽屏会话选择和新建入口，标准调试包安装后打开总览和草稿弹层。API 26 标准调试包为 71,790,871 字节，SHA-256 为 `39d8a2f3893ea8e44d0cae42dae60bfc320b8d18d94b9ab72a3a80498e96036c`。隔离包为 71,790,941 字节，SHA-256 为 `8e3e82eded9753146939a7d7bbdbba79a4ebca5950e71e960cc59919d14fe901`。各核对 160 项构建输入，ARM64 与 x86_64 Rust 静态库摘要均与 dev111 一致。

Windows 本机 Codex 登录仍待移植。实体设备、真实模型服务及断电恢复仍待验证。

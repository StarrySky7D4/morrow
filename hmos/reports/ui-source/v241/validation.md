# v241 卡片变更检查点

`codex/ArkTsUI` · Rust 核心源码 · 当前设备包 `dev230`

## Windows 复用

- 沿用 Windows `test.58` 的变更元数据、游标和通道消息格式。原资料库、插件摘要和确定的卡片集合共同绑定观察范围。变更页从已提交的卡片事件中读取标识、修订和摘要。读取遵循原有条目、时间及字节预算。[Windows 元数据协议](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/core/src/changes_metadata.rs) · [Windows 变更页](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/core/src/store/changes_metadata.rs#L541-L592)
- ACK 回执和续读游标一起提交。检查点查询在一个 SQLite 快照内核对原回执、所选卡片与已确认的游标，返回书签状态和是否有待读事件。接收方探针绑定原宿主连接，在连接关闭、撤销或宿主退出后失效。[Windows 回执事务](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/core/src/store/channel_journal.rs#L489-L545) · [Windows 检查点读取](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/core/src/store/changes_history.rs#L132-L207)
- 现有鸿蒙 v23 资料库先进入 Windows 同格式的 v24 ACK 台账，再进入鸿蒙 v29 变更索引。迁移用永久事件回填索引。v29 用于区分鸿蒙的本地表结构。Windows 备份从已有的快照导入入口恢复。

## 宿主验证

- Windows 离线 Rust 回归覆盖 23 个测试套件，293 项通过，7 个由父测试按需启动的子进程入口保持忽略。本轮采用 Windows 原始协议向量，验证所选卡片分页、异库游标拒绝、跨观察窗口的 ACK 检查点和原连接关闭后的失效。旧文件回执、签名归档和授权测试也已通过。
- 在两段迁移各自的提交前后终止子进程，重开前的持久版本依次为 v23、v24、v24、v29。重开后均读到合成旧库的原卡片和待读索引，ACK 游标保持空。分别核对了索引回填与原有文件回执迁移。
- 本地证据在 `hmos/.build/v241-card-changes-core`。保留了归档和链接阶段的磁盘失败记录。宿主测试使用 C 盘隔离目标，续跑链接关闭 PDB 输出，大型归档按原数据量串行复测。14 个已归档缓存的无损压缩均通过长度及 SHA-256 核对。D 盘仍无可用空间。[MSVC 链接参数](https://learn.microsoft.com/en-us/cpp/build/reference/linking) · [MSVC `/DEBUG:NONE`](https://learn.microsoft.com/en-gb/cpp/build/reference/debug-generate-debug-info?view=msvc-170)

## 设备范围

插件宿主授权及鸿蒙观察面板待接入，双 ABI 打包及设备验证待完成。当前已交付的鸿蒙包为 dev230。

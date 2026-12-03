# v129 / dev119 Windows 卡片备份迁移

2026-12-03 · `0.1.0-hmos-dev.119` · `1000119` · `codex/ArkTsUI`

## 实现

- 「内容保护」和启动恢复页提供「导入 Windows 备份」。使用 Windows 版的 `.morrowbackup` 中的已保存卡片，包括正文、待办、收藏、回收站状态和附件原件。导入后的卡片按原库创建顺序写入独立资料库，鸿蒙签名历史从导入开始。[Windows 备份面板](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/protection_backup.dart)
- Rust 流式读取原快照帧，校验数据库摘要，在临时只读连接中按归档公钥核对备份里的签名链、卡片及附件关联。已保存卡片的最新状态与原变更回执配对核查。历史 V1 待办沿用 Windows 相同的迁移逻辑，重复任务的待确认状态可继续核对。[Windows 快照实现](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/audit/src/snapshot.rs) · [Windows 待办迁移](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/plugins/workbench/src/tasks_v2.rs)
- 选库记录在新库的附件和内容通过读回校验、待封存队列清空后才写入。Windows 文件通过专用迁移入口采集卡片，鸿蒙原签名身份的本机恢复沿用现有入口。

## 验证

- 用 Windows test.58 源码 `fb901c5beeb2024ca0d0773667f943fe42e7c386` 的原生备份入口生成合成归档，数据库 schema 为 28。归档含 V2 项目、V1 实验卡片、回收站卡片、内部记录、未封存的最新编辑和 3,145,745 字节的附件。
- Rust 宿主 261 项通过，23 项默认忽略。共享 Core 39 项通过，1 项默认忽略，包括拒绝与原提交回执不符的卡片。ArkTS 模型与工具测试 1,527 项通过。
- 5555 模拟器在两类导入入口分别拒绝不匹配的平台文件，并拒绝截断的 Windows 备份。完整备份导入 3 张卡片和 1 个附件，重启后打开新库。
- 在最终包上复核了 Markdown 正文、已完成待办、两个待确认的旧版同名待办、收藏和回收站。通过鸿蒙界面另存的附件与 Windows 原件逐字节一致，SHA-256 为 `2f4e681efaa4fd0c2459214949b741ea2070ae808f14b10bacc9ec61df8aa771`。切回原库后可以找到原库自己的卡片。
- 标准包与模拟器夹具逐项核对了 161 个应用输入及 ARM64 和 x86_64 的 Rust 静态库。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准 | 72,360,833 | `4b99247c3ee079c786ab1e2feca014bd9dd009fbce0033ff7a81d515fb4f9791` |
| 隔离测试库 | 72,360,903 | `e2e7efa241401c79d9084b153648090cf9b566620beeee2fb01a917f05a0d805` |

迁移范围是已保存卡片及其附件。Windows 的草稿、宿主配置和原签名历史属于后续迁移范围，真机验收仍待完成。

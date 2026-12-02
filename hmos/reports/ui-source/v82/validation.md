# v82 草稿历史与归档

2026-12-02 调试版为 `0.1.0-hmos-dev.72` / `1000072`。从「草稿」打开「草稿历史」，可以只读查看已停用与已归档的记录。宽屏并排显示列表与详情，窄屏从详情逐级返回。详情显示原文、假设、观察、待办和历史附件的名称与大小。[Flutter 草稿历史源码](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/editor_draft_history_dialog.dart#L196-L378)

日常与归档分开计数。归档前核对已停用草稿的版本、原请求摘要、附件状态和关联记录。归档后保留原记录与事务回执。通过系统选择器保存的 HMOS 历史 JSON 包含原始输入、选区、附件元数据和关联日志。已释放的附件原件无法从历史导出恢复。[Windows 归档逻辑](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/workbench_host/src/editor_draft/archive.rs#L348-L564) · [Windows 关联记录](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/workbench_host/src/editor_draft/archive_auxiliary.rs)

## 模拟器验证

Pura X View2 和 TripleFold 均安装最终产品调试包，验证草稿历史入口、额度及返回行为。使用独立测试应用在两台模拟器上验证了以下场景。测试数据库由相同 Rust 入口创建。产品包与测试包的 Morrow 共享库按架构核对，差异限于 ELF 构建标识。

| 场景 | 实际结果 |
| --- | --- |
| 查看历史 | 在用草稿不出现在历史。已停用的记录展示原文和附件元数据，未完成附件决定禁用归档 |
| 宽屏切换 | 依次选择受阻、已归档和可归档记录，标题、详情及操作状态随选择更新 |
| 归档与重启 | 日常记录由 3/256 变为 2/256，已归档由 1/4096 变为 2/4096。重启后计数与归档状态一致 |
| 系统选择器导出 | 归档前及重启后共四份 JSON 文件读回校验通过，保留 CRLF、原选区、附件摘要和两笔已关闭的关联日志 |

首轮宽屏验证发现切换记录时详情仍显示旧快照。修正详情随选中快照重新渲染后，在最终包中重跑上述场景。设备验证使用 API 26 x86_64 模拟器。正式受保护宿主、ARM64 真机及签名验证仍待完成。[ArkUI 自定义构建函数](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/arkts-builder/)

## 构建与回归

- 69 个界面及工具测试文件，共 1,460 项通过。再次核对实际读取的 191 个输入文件与测试时的摘要。
- Rust 主机测试 217 项通过，20 项标记为忽略。覆盖原文与历史附件元数据、未完成附件决定拦截、归档请求重放和释放日常额度。ARM64 与 x86_64 原生构建通过。
- 未签名调试包 `dev72-draft-history-final.hap` 为 34,130,601 字节，SHA-256 `0BD33EBBC09D3A768F556E1C3958CFB4BAB3E14E534228E6348ECE9CF5AE9943`。构建日志与设备回执保存在本地 `hmos/.build/v82-draft-history/`。

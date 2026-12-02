# v81 附件放弃决定恢复

2026-12-02 调试版为 `0.1.0-hmos-dev.71` / `1000071`。用户确认放弃一项暂存导入时，HMOS 先保存决定，再执行原请求。从草稿列表或编辑器打开「核对附件放弃决定」，可查看待确认、冲突、已取消和已完成状态。用户可以继续待确认的请求，或者取消仍可取消的请求。已完成的决定显示清理结果。[Flutter 恢复弹窗](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/editor_draft_import_recovery_dialog.dart#L60-L251)

新日志使用 Windows 的决定模型，原附件字节仍由 Rust 暂存记录管理。读取和刷新只查询现有记录。继续前核对原请求及当前草稿版本。提交结果以原暂存事务回执为准，取消写入独立回执。若放弃已确认但清理未完成，列表显示待清理状态，可单独核对。[Windows Protobuf 模型](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/workbench_host/schemas/editor_draft_import_decision.proto) · [Windows 决定事务](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/workbench_host/src/editor_draft_import_decision.rs)

## 模拟器验证

Pura X View2 与 TripleFold 均升级安装产品源码构建的未签名调试包，并确认版本、恢复弹窗的空列表和返回行为。以下有记录的场景在 Pura X View2 的独立测试应用中完成。测试库由相同 Rust 请求入口创建，应用启动时复制一次。

| 场景 | 实际结果 |
| --- | --- |
| 待确认的放弃请求 | 从恢复弹窗继续原请求，回读为已完成 |
| 取消放弃 | 在确认框确认取消，重启后仍可在原草稿中加入该附件 |
| 草稿版本已变化 | 显示冲突和取消入口，取消后回读为已取消 |
| 放弃已确认、清理待核对 | 仅执行清理，回读原放弃决定为已完成 |
| 编辑器直接放弃 | 原编辑器内确认放弃，暂存项退出待处理列表，恢复弹窗出现对应的完成回执 |
| 进程重启 | 回读五笔决定的最终状态 |

首版测试库启动返回 `UnsupportedCardType`。修正工作台目录的日志识别后，通过同库启动及恢复场景。生产包与独立测试包的两架构 ELF 节比对中，Morrow 共享库差异仅为构建标识。两台设备均为 API 26 x86_64 模拟器。正式受保护宿主、ARM64 真机与签名仍待验证。

## 构建与回归

- 68 个界面和工具测试文件，共 1,456 项通过。回读 189 个源文件与测试输入的摘要。新增检查覆盖中断后的继续与取消、清理失败保留已确认结果、草稿版本变化、回执与刷新分离及逐层返回。
- Rust 主机测试 216 项通过，20 项标记为忽略。新增检查验证真实数据库跨重启读取、取消后拒绝原执行、旧版本冲突、清理和工作台目录排除内部记录。ARM64 与 x86_64 原生构建通过。
- 未签名调试包 `dev71-import-decisions.hap` 为 33,805,620 字节，SHA-256 `34384406BD73B255AB6334B3DE3BDA7AA8DEA24A95FCC14DAB81FE88D8FE86CC`。构建日志、设备回执、截图和独立测试包保存在本地 `hmos/.build/v81-import-decisions/`。

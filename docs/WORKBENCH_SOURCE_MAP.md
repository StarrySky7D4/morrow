# 工作台源码导航

从界面追踪一次卡片编辑时，可以依次查看 `lib/pages/card_mutations.dart`、`lib/plugins/workbench_native/content.dart` 和 `workbench_host/src/protocol/cards.rs`。涉及编辑器草稿时，另看两侧的 editor 模块。

## Flutter

| 修改范围 | 入口及职责 |
| --- | --- |
| 启动和应用状态 | `lib/main.dart` 负责启动与存储回退，`lib/app/morrow_app.dart` 管理应用状态和顶层界面。 |
| 工作区 | `lib/pages/studio.dart` 持有状态和生命周期，`workbench_layout.dart` 组合布局，`workbench_commands.dart` 处理命令。 |
| 卡片 | `lib/content/idea.dart` 定义卡片模型。投影、视口、详情、排序、写入分别在 `lib/pages/card_*.dart`。 |
| 编辑器 | `lib/editor/` 按会话、字段、草稿操作、恢复和独立窗口组织。 |
| 插件管理 | `lib/plugins/plugin_library.dart` 组合页面。同名目录处理目录查询、条目、权限、包操作和工具。 |
| 原生通信 | `lib/plugins/workbench_native.dart` 组装 RustWorkbench。同名目录的 `transport.dart` 持有通道和请求队列，其他文件按能力实现接口。 |

这些 Dart 子文件通过 `part` 共享所属库的私有声明。外部调用者继续导入原库入口。与生命周期或动态调用相关的方法保留在对象上，扩展负责具体的界面操作。

## Rust

| 修改范围 | 入口及职责 |
| --- | --- |
| 宿主请求 | `workbench_host/src/protocol.rs` 保留公开入口。子目录的 `frame.rs` 校验帧，`routing.rs` 区分调度动作，`business.rs` 分派业务。平台特定处理沿用条件编译。 |
| 代理任务 | `workbench_host/src/agent_tasks/worker.rs` 持有执行线程和资源，`worker/scheduler.rs` 管理调度器租约、退出确认和待回收记录。 |
| 插件 I/O | `plugin_runtime/src/io_jobs.rs` 定义公共接口。子目录的 `admission.rs` 接收任务，`worker_loop.rs` 串行处理队列，`execution.rs` 执行任务，`report.rs` 处理结果。 |
| Windows 文件操作 | `plugin_runtime/src/io_jobs/mutation_commands.rs` 定义会话和上限。同名目录拆分目标选择、预算、批准、暂存、提交、执行和历史查询。 |

改动影响文件操作的模块时，同时检查 `tool/verify_guest_mutation_content_crash.ps1` 和 `tool/verify_guest_mutation_crash_recovery.ps1` 的源码指纹清单。运行 `python -m unittest discover -s tool/tests -p test_mutation_source_inventory.py` 可检查拆分后的文件是否都在对应清单内。

## 定向回归

在仓库根目录、已安装并锁定依赖的环境中运行。Windows 目录选择用例使用 `D:\build_cache` 下的独立临时目录。

```powershell
flutter test --no-pub test/modern_workbench_ui_test.dart test/mixed_workspace_ui_test.dart test/plugin_library_test.dart
cargo test --locked --manifest-path workbench_host/Cargo.toml --lib
cargo test --locked --manifest-path plugin_runtime/Cargo.toml --features packages --lib --test io_jobs --test mutation_owner
```

Windows 预览包的构建和原生集成检查见 [README](../README.md#从源码运行)。运行原生用例前，分别将 `MORROW_WORKBENCH_HOST` 和 `MORROW_WORKBENCH_PACKAGE` 指向构建出的宿主和内置包，避免跳过依赖它们的检查。

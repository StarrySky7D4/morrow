# 工作台源码导航

从界面追踪一次卡片编辑时，可以依次查看 `lib/pages/card_mutations.dart`、`lib/plugins/workbench_native/content.dart` 和 `workbench_host/src/protocol/cards.rs`。涉及编辑器草稿时，另看两侧的 editor 模块。

## Flutter

| 修改范围 | 入口及职责 |
| --- | --- |
| 启动和应用状态 | `lib/main.dart` 负责启动与存储回退，`lib/app/morrow_app.dart` 管理应用状态和顶层界面。 |
| 异常退出和重开 | `lib/plugins/session_coordinator.dart` 跟踪当前会话和进程退出。`workbench_owner_management.dart` 核对原始回收证明。`workbench_recovery.dart` 处理检查、确认和手动重开。资源回收不改变业务操作的结果。 |
| 草稿显示 | `lib/editor/new_idea_dialog.dart` 负责编辑和只读预览。分类和阶段显示名来自 `lib/plugins/workbench_labels.dart`。保留存储值和用户自定义名称。 |
| 外观与特效 | `lib/appearance.dart` 保留原导入路径。`lib/appearance/settings.dart` 定义参数，`palette.dart` 合并主题和特效，`scope.dart` 提供上下文和动效时长。特效描述符只依赖设置类型。 |
| 玻璃与弹窗 | `lib/appearance/glass.dart` 处理材质和表面绘制，`studio_dialog.dart` 管理弹窗布局、拖动和关闭。 |
| 新拟态控件 | `lib/neumorphic_controls.dart` 导出原控件。`lib/controls/` 按表面绘制、主题、滑块、开关和勾选控件组织。输入框和复选框直接复用绘制层，避免与控件主题相互导入。 |
| 工作区 | `lib/pages/studio.dart` 持有状态和生命周期，`workbench_layout.dart` 组合布局，`workbench_commands.dart` 处理命令。 |
| 卡片 | `lib/content/idea.dart` 定义卡片模型。投影、视口、详情、排序、写入分别在 `lib/pages/card_*.dart`。 |
| 卡片关联 | 日程、倒计时和计时器共用 `lib/ui/linked_card_picker.dart`。工作区在 `lib/pages/schedule_actions.dart` 生成标题、分类和 ID 等展示信息，选择器只为可见范围构建列表项。用 `test/linked_card_picker_test.dart` 检查大列表、同名选择与计时器刷新。 |
| 编辑器 | `lib/editor/` 按会话、字段、草稿操作、恢复和独立窗口组织。 |
| 插件管理 | `lib/plugins/plugin_library.dart` 组合页面。同名目录处理目录查询、条目、权限、包操作和工具。 |
| 原生通信 | `lib/plugins/workbench_native.dart` 组装 RustWorkbench。同名目录的 `transport.dart` 持有通道和请求队列，其他文件按能力实现接口。 |
| 草稿协议 | `lib/plugins/editor_draft_codec.dart` 保留公开编解码接口。同名目录中的 `validation.dart` 校验长度和身份，`request.dart` 编解码请求，`handoff.dart` 和 `proposals.dart` 处理交接。读取结果时从 `envelope.dart` 进入记录、谱系与归档解码。 |

这些 Dart 子文件通过 `part` 共享所属库的私有声明。外部调用者继续导入原库入口。与生命周期或动态调用相关的方法保留在对象上，扩展负责具体的界面操作。

## Rust

| 修改范围 | 入口及职责 |
| --- | --- |
| 宿主请求 | `workbench_host/src/protocol.rs` 保留公开入口。子目录的 `frame.rs` 校验帧，`routing.rs` 区分调度动作，`business.rs` 分派业务。平台特定处理沿用条件编译。 |
| 插件目录 | `workbench_host/src/plugin_catalog.rs` 管理查询、导入、转换和表单。子目录的 `decisions.rs` 处理选择校验、批准、启停和卸载。涉及通道停止时同时检查 `channel_tasks.rs`，复验见[插件管理](PLUGIN_APPLICATION_MANAGEMENT.md#复验入口)。 |
| 代理任务 | `workbench_host/src/agent_tasks/worker.rs` 持有执行线程和资源，`worker/scheduler.rs` 管理调度器租约、退出确认和待回收记录。 |
| 插件 I/O | `plugin_runtime/src/io_jobs.rs` 定义公共接口。子目录的 `admission.rs` 接收任务，`worker_loop.rs` 串行处理队列，`execution.rs` 执行任务，`report.rs` 处理结果。 |
| Windows 文件操作 | `plugin_runtime/src/io_jobs/mutation_commands.rs` 定义会话和上限。同名目录拆分目标选择、预算、批准、暂存、提交、执行和历史查询。 |
| 草稿传输 | `workbench_host/src/editor_draft_api.rs` 保留动作分派与契约摘要。子目录的 `requests.rs` 读取请求，`replies.rs` 构造响应，`transfer.rs` 绑定上传与下载。调整报文时同时检查 Dart 编解码和宿主测试。 |
| 插件通道 | `plugin_runtime/src/channel.rs` 持有队列和通道生命周期。子目录的 `producer.rs` 处理生产端背压和确认，`dispatch.rs` 处理每次请求，`invocation.rs` 管理等待和任务结束。 |
| 数据库 | `core/src/store.rs` 声明版本并提供卡片操作。`store/connection.rs` 负责准入、按版本迁移与连接初始化，`store/integrity.rs` 检查同一快照的记录和审计绑定。调整迁移时同步检查 `tool/inspect_build_inventory.py`。 |
| 证据分块 | `core/src/store/evidence_chunks.rs` 是读写入口。子目录的 `pipeline.rs` 和 `reuse.rs` 实现并行验证与事务内复用，`parallel_tests.rs` 检查错误顺序与工作线程收尾。 |
| Linux 存储 | `core/src/linux_storage/sqlite_vfs.rs` 持有受保护的连接。子目录按注册、描述符、文件回调和 SQL 授权拆分。受限存储 `core/src/store/linux_protected.rs` 只支持部分操作。 |
| Linux 控制器测试 | `linux/native_supervisor/src/controller_transport.rs` 管理启动通道，`controller_transport/frames.rs` 负责帧读写。`guardian_fixture/` 中的 `wire.rs` 传递消息和描述符，`witness.rs` 核对退出与输出回收。 |
| Windows 子进程 | `native_pipe_win_001/src/job_process.rs` 保留启动接口。子目录的 `environment.rs` 处理环境，`stdio.rs` 创建管道，`native.rs` 封装系统调用，`owner/` 管理创建、恢复、观察和句柄回收。 |
| Windows 开库 | `workbench_host/src/main.rs` 在监督与身份检查通过后调用 `native_pipe_win_001/src/startup_qos.rs`。仅在开库时确认已接通电源、节电关闭、进程和当前线程均采用自动策略后，才为当前线程请求 HighQoS。退出开库作用域时恢复自动策略。登记、后台校验线程、后续请求及完整性校验规则不变。 |

改动影响文件操作的模块时，同时检查 `tool/verify_guest_mutation_content_crash.ps1` 和 `tool/verify_guest_mutation_crash_recovery.ps1` 的源码指纹清单。运行 `python -m unittest discover -s tool/tests -p test_mutation_source_inventory.py` 可检查拆分后的文件是否都在对应清单内。

## Windows 独立窗口

从 `windows/runner/detached_widgets.cpp` 跟踪 Flutter 消息与窗口生命周期。子目录 `detached/` 中的 `controls.cpp` 处理控件和命中测试，`text.cpp` 统一换行与字符编码，`drawing.cpp` 提供绘制工具，`card_preview.cpp`、`editor_paint.cpp` 和 `widget_paint.cpp` 分别绘制卡片预览、编辑器和小组件。

在已完成 Windows x64 Release 构建的工作目录中，单独运行原生交互测试。测试在独立桌面打开窗口并使用进程内 Flutter 消息回环，不切换当前桌面。测试程序输出在构建目录的 `native-tests` 下。

```powershell
cmake --build build/windows/x64 --config Release --target check-detached-widgets
```

## Rust 集成测试

以下测试保留原 Cargo 测试目标。入口持有共用夹具，按职责用 `include!` 引入同名子目录中的用例。精确筛选仍使用原有的测试名。新增用例时，在对应子文件中添加测试。新建分组时，在入口登记文件，并检查 `-- --list` 输出。

| 测试入口 | 用例位置 |
| --- | --- |
| `extensions/agent-session-exec-v1-r2/tests/session.rs` | `session/` 负责写入与检查点、准入、分叉与完整性、容量、清退、代际和压缩。 |
| `extensions/agent-session-exec-v1-r2/tests/safe_exec.rs` | `safe_exec/` 负责报告、超时与重启、领取权限、Unix 回调、核对和清退。 |
| `plugin_runtime/tests/mutation_owner.rs` | `mutation_owner/` 负责计划发现、草稿、执行、所有权和预算、上传、取消。已有的 Wasm、故障和批准测试保留在 `support/`。 |

在 Windows 上执行下列命令。第二条覆盖常规文件变更。三种语言的 9 项 Wasm 用例另用 `tool/verify_plugin_mutation_wasm.ps1` 准备插件并运行。Unix 回调在 Linux 上执行第一条命令时覆盖。

```text
cargo test --locked --manifest-path extensions/agent-session-exec-v1-r2/Cargo.toml
cargo test --locked --release --manifest-path plugin_runtime/Cargo.toml --features packages --test mutation_owner -- --test-threads=1
```

## 定向回归

Windows 外观回归覆盖明暗控件、样式切换、弹窗和保存后重开。[截图基准说明](../test/goldens/README.md)列出字体和 Flutter 版本。运行后请确认亮色和暗色两项都执行了。

```powershell
flutter test --no-pub test/appearance_test.dart test/neumorphic_controls_gallery_test.dart test/ui_style_workflow_test.dart test/experimental_style_workflow_test.dart test/surface_style_transition_test.dart
```

在仓库根目录、已安装并锁定依赖的环境中运行。下列 Rust 命令只选取指定测试目标，避免无意启动需要其他输入的目录监听用例。

```powershell
flutter test --no-pub test/modern_workbench_ui_test.dart test/mixed_workspace_ui_test.dart test/plugin_library_test.dart
cargo test --locked --manifest-path workbench_host/Cargo.toml --lib
cargo test --locked --manifest-path plugin_runtime/Cargo.toml --features packages --test io_jobs --test mutation_owner -- --test-threads=1
```

### Windows 插件运行时无屏回归

包含运行时库、文件事务、原生目录监听和共享读取进程。先准备好 Rust、Cap'n Proto、离线 Cargo 依赖和三个原始模块。将 `--watch-modules` 指向包含 `watch-rust.wasm`、`watch-c.wasm`、`watch-cpp.wasm` 的目录。脚本依据[原始模块清单](qualification/evidence/resume-20261105-watch/cold-watch-build.json)中的长度和 SHA-256 核对输入。清单中的旧路径无需存在。只有重编译模块且摘要不符时，保留差异，另行核对原件。

```powershell
python -B -m unittest discover -s tool -p test_verify_plugin_runtime_windows.py
python -B tool/verify_plugin_runtime_windows.py --watch-modules 'D:\build_cache\watch-modules'
```

第二条命令为每次运行在 `D:\build_cache` 正下方新建一层临时目录。再嵌套一层会增加持有的祖先句柄，影响八个资源的替换上限测试。脚本只给子进程设置临时路径和回执路径，按单线程执行 `packages` 配置下的默认用例。请保留输出目录中的 `plan.json`、`cargo.log`、`result.json` 和分项回执。失败时脚本不会自动重试。结果不覆盖实际弹窗、显式忽略的专项用例或发布验收。

### 存储与草稿

存储与草稿协议的定向检查可在对应工具链就绪后分别运行。

```powershell
python -m unittest discover -s tool/tests -p test_build_inventory.py
cargo test --locked --manifest-path core/Cargo.toml --lib --tests --example plugin_package
cargo test --locked --manifest-path workbench_host/Cargo.toml --lib editor_draft_api::
flutter test --no-pub test/workbench_owner_recovery_test.dart test/workbench_recovery_test.dart test/editor_draft_resume_action_test.dart
flutter test --no-pub test/editor_draft_codec_test.dart test/editor_draft_resume_codec_test.dart test/editor_draft_handoff_codec_test.dart test/editor_draft_handoff_proposal_codec_test.dart test/editor_draft_history_codec_test.dart test/editor_archive_maintenance_codec_test.dart
```

以下首条命令在 Linux 运行。后两条在 Windows 运行，分别覆盖默认配置和会话验收功能。

```text
cargo test --locked --manifest-path linux/native_supervisor/Cargo.toml
cargo test --locked --manifest-path native_pipe_win_001/Cargo.toml
cargo test --locked --manifest-path native_pipe_win_001/Cargo.toml --features c28-product-session-qualification
```

Windows 预览包的构建和原生集成检查见 [README](../README.md#从源码运行)。运行原生用例前，分别将 `MORROW_WORKBENCH_HOST` 和 `MORROW_WORKBENCH_PACKAGE` 指向构建出的宿主和内置包，避免跳过依赖它们的检查。

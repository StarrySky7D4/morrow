# v243 / dev232 卡片变更逐页授权与续读

`0.1.0-hmos-dev.232` · `1000232` · `codex/ArkTsUI`

## Windows 对齐

- 插件管理支持核对当前续读位置、选择每页条数并复核后读取一页。确认窗口展示卡片集合、插件版本与包摘要、记录字段和起始位置。用户可将原资料库的确认游标填回书签字段。观察面板继续显示待读状态。[Windows Flutter 通道任务界面](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/channel_task_manager.dart)
- Rust 复用原 Events 通道编码、永久卡片事件、游标和 ACK 事务。每页限定已复核的插件选择、资料库、卡片和起始游标。通过原版 SDK 的 Wasm 来宾读取元数据并发出 ACK，每条回执和游标同时提交。已退居旧位置的书签可核对，续读使用当前确认位置。[Windows 来宾](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/extensions/changes-metadata-v1/guests/rust/src/lib.rs) · [Windows 变更源](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/plugin_runtime/src/channel/changes.rs)
- 复用工作台原有富文本输入实现宽屏键鼠模式。可按需切换软键盘。观察文案直接绑定最新查询结果，修复 dev231 窄屏测试中停留在初始文案的现象。

## 已验证

- 60 项 Rust 测试和 21 项 ArkTS 模型测试通过。Rust 集成测试使用从 Windows 固定提交构建的原版来宾，验证所选卡片分页、元数据隔离、重复提交拒绝、旧书签拒绝和真实持久 ACK。来宾包 SHA-256 为 `1403ef15a77e65406be13d1709e88792d861a2a6fe721e85aa80306c196520a5`。
- API 26 宽屏模拟器 `127.0.0.1:5557` 安装 x86_64 隔离包，保留测试资料库。键鼠填写卡片 ID 和页大小，确认框可复核原范围。取消确认后界面没有产生回执。随后每页批准一条，第一条 ACK 后显示还有待读变更，使用其游标读第二条后显示已追平。观察面板同步更新。强制停止再启动后，核对读回第二页的原游标。
- 窄屏 `5555` 已完成 dev231 插件导入、确认观察范围和面板渲染记录。更新 dev232 时安装器返回 `9568288`。对本轮创建的隔离应用执行保留数据的卸载后，dev232 与原 dev231 的回装仍受设备空间阻塞。隔离应用数据目录仍在。窄屏 dev232、ARM64 真机运行以及 Windows 的等待下一页一次运行入口待验证或接入。

## 产物

`morrow-hmos-dev232-card-changes-dual-abi-unsigned.hap` 共 75,556,473 字节，SHA-256 为 `e27d07571d4e3abd9016a0e21dbc32451d74e12cf9cd5c1ed1e35e56692a6272`。已核对包版本、ArkTS 字节码及两种 ABI 的原生入口。宽屏隔离包的 x86_64 原生库与标准包逐字节一致。构建输入、测试日志及复核窗口、回执与重启截图保存在 `hmos/.build/v243-reviewed-changes`。为构建无损压缩了 12 个 C 盘旧缓存，每个文件均通过原长度和 SHA-256 核对。

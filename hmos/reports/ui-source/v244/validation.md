# v244 / dev233 等待下一页变更

`0.1.0-hmos-dev.233` · `1000233` · `codex/ArkTsUI`

## Windows 对齐

- 插件管理支持勾选「等待下一页变更并运行一次」。确认窗口展示选中的卡片、插件版本、包摘要、起始位置、页大小及字段范围。等待和读取共用一次批准和最多 30 秒的期限，插件声明可收窄该期限。[Flutter 通道任务界面](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/channel_task_manager.dart)
- Rust 保留原资料库、插件绑定、目录修订、卡片集合及当时已确认的游标。轮询仅核对状态。出现待读变更后，宿主验证原范围仍有效，再用原批准运行一页并提交 ACK。取消、期限已到、绑定改变或原游标推进时，原批准失效。[Windows 等待宿主](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/workbench_host/src/channel_tasks/waiting.rs) · [Windows 等待控制器](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/changes_page_wait.dart)
- 鸿蒙允许等待期间离开插件管理，在同一资料库编辑卡片。切到后台时暂停前端核对，回前台沿用原期限。等待应答丢失时，可核对原任务状态。执行应答丢失时，可核对原范围的持久游标。

## 已验证

- 12 项 Rust 插件宿主测试与 25 项 ArkTS 插件模型测试通过。覆盖无关卡片变化、已可读取却未认领时取消、超时、原插件或游标变化、一次性认领、迟到应答及后台恢复。
- API 26 x86_64 宽屏隔离包在 `127.0.0.1:5557` 上验证。已追平的测试卡片进入等待后，退出插件管理并保存一次编辑。重新打开插件管理时可见一条 ACK 和新的游标，从批准到在界面观察到回执用时约 16 秒。随后取消第二次等待，再编辑同一卡片。核对结果显示仍有待读变更，确认游标与第一条回执一致。
- 窄屏 `5555` 安装 dev233 时设备 `/data` 可用 598 MiB，安装器返回 `9568288`。窄屏安装与运行和 ARM64 真机运行待验。

## 产物

`morrow-hmos-dev233-wait-changes-dual-abi-unsigned.hap` 共 75,629,526 字节，SHA-256 为 `eeb469eb6b647cc41b1c5665112a6eac352eca9a55a95f95389ebf37402b5f1c`。已核对版本、ArkTS 编译产物和 x86_64、ARM64 原生入口。宽屏隔离包的 x86_64 原生库与标准包逐字节一致。构建输入、安装日志、复核截图和 ACK 记录保存在 `hmos/.build/v244-wait-one-changes-page`。

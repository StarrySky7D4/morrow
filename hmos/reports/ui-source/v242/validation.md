# v242 / dev231 卡片变更观察

`0.1.0-hmos-dev.231` · `1000231` · `codex/ArkTsUI`

## Flutter 对齐

- 对照 Windows Flutter `test.58` 的观察面板。插件管理提供卡片 ID、可选续读书签与范围复核。复核显示插件版本、包摘要和所选卡片。卡片菜单可复制 ID，当前游标也可复制。[Flutter 观察面板](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/changes_watch_controls.dart)
- 每个工作台可同时观察一组卡片，最长一小时。关闭插件管理后，前台每三秒继续核对。应用进入后台时暂停查询，回前台按原期限恢复。停止、切换资料库或原插件绑定失效后结束这次观察。[Flutter 观察生命周期](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/card_changes_watch.dart)
- Rust 沿用原通道声明格式和 v241 检查点查询。宿主每次核对当前插件目录修订、已启用的包摘要、卡片集合和原书签。观察只读取待读状态与已确认游标。插件逐页授权读取、来宾执行和 ACK 的鸿蒙入口待接入。[Windows 宿主检查](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/workbench_host/src/channel_tasks.rs) · [v241 检查点](../v241/validation.md)

## 验证

- 59 项 Rust 测试通过，覆盖变更元数据、插件包、IO 包、通道回执和插件管理。新增用例核对启用状态、原包摘要与目录修订、卡片筛选、异源书签和普通转换入口隔离。
- 19 项 ArkTS 模型测试通过，覆盖复核范围锁定、关闭面板后续查、晚到响应、后台到期及原有插件任务。首次构建发现 ArkTS 构造函数参数声明限制，改用显式字段声明后编译与打包通过。
- 两台模拟器确认仍运行 `dev230`。D 盘无可用空间，`dev231` 的安装、界面渲染及设备交互待验。

## 产物

`morrow-hmos-dev231-dual-abi-unsigned.hap` 共 75,341,535 字节，SHA-256 为 `374508ad43a75457d4174857964d94744dd7a4ddf81aa020ddf721f016c54ca2`。已核对版本、ArkTS 编译产物，以及包内 x86_64 和 ARM64 原生库的 ELF 架构与检查点入口。构建日志和校验记录保存在 `hmos/.build/v242-card-changes-watch`。为腾出构建空间，无损压缩了 C 盘的 24 个旧构建缓存文件，每个文件均通过原长度和 SHA-256 核对。

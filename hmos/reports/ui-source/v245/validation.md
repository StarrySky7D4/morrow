# v245 / dev234 停止读取卡片变更

`0.1.0-hmos-dev.234` · `1000234` · `codex/ArkTsUI`

## Windows 对齐

- 插件管理在读取已批准的直接页或由等待认领的页时提供「停止读取」。界面先显示正在停止，收到原任务的结果后显示已停止及可核实的确认条数和游标。可以用该游标继续读取。[Flutter 通道任务界面](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/channel_task_manager.dart)
- ArkUI NDK 通过独立入口向原提交 ID 发出停止信号。Rust 在后续读取和 ACK 提交前检查信号，保留已提交的 ACK。与最终提交并发时，以资料库中核实的回执为准。回执无法核实时，沿用「核对原范围」入口。[Flutter 通道会话](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/channel_task_session.dart)

## 验证

- Rust 主机库测试 302 项通过、23 项按默认配置跳过。其中 15 项覆盖卡片变更和插件宿主。SQLite 事务测试在第一条 ACK 落盘后发出停止信号，核对第二条提交被拒、第一条回执在重开资料库后仍可读取、后续变更保持待读。直接页和等待认领的原批准均只能使用一次。
- 28 项 ArkTS 插件模型测试通过，覆盖队列中的停止、原提交 ID 的停止、部分回执、迟到停止以及不确定结果的核对。
- API 26 x86_64 宽屏模拟器 `127.0.0.1:5557` 上，直接读取上一版保留的一条待读变更并推进游标。随后开始等待，返回同一资料库保存一次编辑，再打开插件管理时看到 `1 / 1` 条确认及第二个新游标。运行中点停、窄屏操作和 ARM64 真机运行待实测。

## 产物

`morrow-hmos-dev234-stop-changes-dual-abi-unsigned.hap` 共 75,653,927 字节，SHA-256 为 `b205705430ce9b320d497ce72aa025c8c60aa3bb9b010e9fe51c193aa5a6906e`。已核对版本、ArkTS 编译产物以及 x86_64 和 ARM64 原生入口。宽屏隔离包的 x86_64 原生库与标准包逐字节一致。构建输入、安装日志、界面截图和游标记录保存在 `hmos/.build/v245-stop-reviewed-changes`。

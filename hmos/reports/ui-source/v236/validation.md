# v236 / dev226 Codex 面板关闭后的请求续行

`0.1.0-hmos-dev.226` · `1000226` · `codex/ArkTsUI`

## Flutter 对齐

- Windows Flutter 由当前资料库的工作台持有 Codex 会话与停止回调。鸿蒙将已确认请求、回复和会话存档交给同一资料库的工作台，窄屏浮层和宽屏侧栏都从该存档恢复。关闭 Codex 面板后，当前前台资料库中的请求可继续执行。切换资料库、退出工作台或应用进入后台时停止请求。[Flutter 工作台](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L1009-L1011) · [Flutter 请求停止回调](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_assist_card.dart#L408-L422)
- 已确认请求在发送前保存到原会话。继续读取引用时沿用本轮批准的卡片修订和附件校验，回复只写入原会话。其他会话的草稿独立保存。

## 验证

- 55 项 Codex 定向测试通过。新增覆盖关闭订阅后继续请求、切换会话后准确归档、重开后手动停止，以及冷启动读回。
- 窄屏模拟器 `5555` 安装 dev226 隔离包。确认发送后，首轮回环响应等待设备确认面板已关闭。面板关闭期间完成 `morrow_read` 卡片读取和第二轮响应。重新打开面板和冷启动均读回原会话的同一回复。服务端共记录两次 POST。
- 宽屏模拟器 `5557` 安装同版本并打开 Codex 侧栏。回环配置输入被系统输入法授权页打断，宽屏请求续行待实测。真机和真实生成模型待验证。
- 构建前对 11 个生成的原生构建文件执行无损 NTFS 压缩，逐一核对压缩前后的文件长度及 SHA-256。C 盘可用空间由约 21 MiB 增至 222 MiB，D 盘由约 44 MiB 增至 67 MiB。

## 产物

标准未签名双 ABI HAP 为 `morrow-hmos-dev226-dual-abi-unsigned.hap`，共 74,953,507 字节，SHA-256 为 `50a72203b84a127db2e76a4ace96444a28794357d3e39c85966cfd04350c5ac0`。两种 ABI 使用已核验的原生 Rust 和 NDK 库。隔离包、构建输入、窗口回执和回环日志保存在 `hmos/.build/v236-workbench-navigation`。

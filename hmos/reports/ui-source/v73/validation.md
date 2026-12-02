# v73 卡片位置与宽屏重排

2026-12-02 调试版为 `0.1.0-hmos-dev.63` / `1000063`。工作台在更新可见列表时记录每张卡片的位置。实验编号绑定该位置，标题排序、筛选与自定义顺序沿用卡片身份。卡片菜单也从同一个列表定位前后卡片。概览和小项目按 Flutter 的 460 vp 与 660 vp 分栏阈值排列，列距与行距均为 14 vp。[Flutter 分区阈值](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L2601-L2621) · [Flutter 瀑布流布局](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/workspace_viewport.dart)

## 模拟器验证

- TripleFold 使用独立测试应用和 Rust 创建的 11 张测试卡片，其中有 8 个不同高度的项目和 3 条实验记录。开发副本核对了 111 项构建输入，差异限于包名和测试库子目录。写入的是该测试应用的独立库。[HarmonyOS 应用沙箱调试](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/ide-device-file-explorer/)
- 右侧外观面板展开时，项目区宽 1,580 px，显示单列。收起面板后宽 2,373 px，显示双列，检查到的不同高度卡片各自保持边界。
- 整卡长按将右列的项目 02 拖到左列的项目 01 之前。再次拖到列间空白处松手，原顺序保持。恢复单列和结束进程后重开，仍按 02、01 显示，卡片身份一致。
- 实验页标题排序后，卡片 A、B 分别显示 `EXP 01`、`EXP 02`。通过卡片菜单前移 B，编号改为 B 01、A 02。筛选只显示 A 时编号为 01，清除筛选后 A 回到 02。
- 两台模拟器均安装本轮调试包。Pura X View2 在现有库中确认两张不同高度的项目卡保持单列，TripleFold 验证普通应用在宽屏打开项目页。两台模拟器均为 x86_64，ARM64 运行、物理键鼠及折叠状态切换待验。

## 构建与回归

- 66 个测试文件共 1,428 项通过。186 个实读输入在测试后哈希一致。数据源回归覆盖位置变动、原卡片身份和筛选清除后的索引。
- 双 ABI 未签名调试包 `dev63-workspace-layout.hap` 为 32,963,057 字节，SHA-256 `CFE227156FB7045FBE9DC93BC14026752F7EC1D83609DFACC6358394849D9389`。四个原生共享库与 dev.62 逐字节相同。设备截图、测试回执和构建日志保存在本地 `hmos/.build/v73-workspace-layout/`。

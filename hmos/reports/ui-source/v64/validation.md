# v64 工作台分页读取和单卡更新

2026-12-02 的调试版为 `0.1.0-hmos-dev.54` / `1000054`。工作台启动沿用 SQLite 的同一份 WAL 读快照，分批把完整卡片交给界面。每批最多 32 张，按序列化大小控制在约 512 KiB。超过目标大小的单张卡片独立传输。界面校验分页身份、顺序和结束回执后再展示列表。保存、收藏、待办等变更按身份回读完整卡片，保留原操作回执。重新编辑和保存恢复读取对应卡片。[Flutter 原生工作区分页](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/workbench_native.dart#L2855-L2868) · [Rust 读快照](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/core/src/store/card_snapshot.rs)

查询按页向原 Rust 筛选和排序计划提供完整记录，避免预先积累整库正文。草稿、媒体、字体等内部记录继续走原分类。新版工作台的卡片读取与手动排序上限为 10,000 张，开发库写入仍受 1,024 条和 64 MiB 的核心事件预算约束。既有原生调用协议沿用此前的默认上限。大库传输结束后，界面仍保存完整卡片列表，峰值内存、首屏时间、滚动帧时和正式受保护宿主仍待验证。[Flutter 卡片排序上限](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/card_order_preferences.dart)

## 验证

- Rust 211 项库测试和 3 项附件执行器测试通过，20 项明确忽略。新检查读取 260 张卡片，在翻页中途新增记录并收藏另一张卡，原快照保持原身份和修订。下一次查询看到 261 张卡片和新收藏。另查大小分批、令牌更替和取消。
- ArkTS 及工具通过 1,417 项检查，共 66 个测试文件，207 项输入前后哈希一致。新增检查覆盖实际 Workbench 的 320 张分页、通道内的顺序、失败后重新读取和单卡合并。
- API26 未签名双 ABI 调试包 `dev54-final.hap` 为 32,878,993 字节，SHA-256 为 `B7E69F84D8EB8DE65A15A55585F3C140DCC1C71EA8C24AA96328A2AB71058860`。两种 ABI 的 `libmorrow.so` 均重新构建并打包。
- 两台 API26 x86_64 模拟器均安装最终包并读回 `1000054`。TripleFold 宽屏工作台打开并确认空库结果，Pura X View2 原库升级后显示 14 张卡片，搜索并打开了已有记录。

## 独立测试库

Pura X View2 上使用同版的独立测试包 `dev.morrow.hmos.catalogfixture`，只改应用标识与测试库子目录。两包的 Rust 静态库逐字节一致，原生共享库的加载区段仅构建标识不同。使用开发工具把 Rust 实际提交的 320 张测试卡片导入测试包沙箱，核对了 700,416 字节的数据库摘要。首屏显示 320 张，搜索定位末尾卡片，收藏后回读完整修订，再清空搜索时仍显示 320 张。通过编辑器保存新增卡片后总数为 321。结束进程并重开后，按原身份找到新增卡片，并读回末尾卡片的收藏状态。[HarmonyOS 调试应用沙箱](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/ide-device-file-explorer/)

构建、回归、包校验、设备布局和截图位于本地 `hmos/.build/v64-paged-workbench/`。

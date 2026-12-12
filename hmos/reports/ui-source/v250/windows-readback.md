# v250 · 将鸿蒙生成的卡片交给 Windows test.58 读取

Windows 原版 Rust 能解析本次测试的四张卡片。Windows test.58 不能直接恢复本次鸿蒙内容库备份。以下实验只使用独立模拟器应用与合成数据，未连接用户资料库。

## 输入

在 dev238 的「内容保护」中执行「备份内容库」，将 [v248 的三张导入卡和一张鸿蒙新卡](../v248/validation.md) 保存为 `morrow-library-1797039157896.morrowbackup`。首次自动操作在保存面板尚未列出下载目录时停下，等待相同面板加载完成后保存。设备和本机核对为 6,294,244 字节，SHA-256 为 `5b1adb0b6c95ccfd1ee3cda67ad3753dd34250788fb2bdae79c1bba64aee106e`。

测试分别核对 Windows `fb901c5beeb2024ca0d0773667f943fe42e7c386` 的 728 个源文件与鸿蒙 `ed3d03bf354ef011645fc1a9711f812b52daf3d5` 的 216 个源文件。两组读取器在本机离线运行。

## 原库恢复的限制

1. Windows 的 `morrow_audit::snapshot::restore` 在校验密钥容器时返回 `Key(Format)`。鸿蒙的签名身份由 HUKS 保护，不能原样交给这个 Windows 入口。
2. 独立校验快照分块和数据库摘要后，Windows 的 `Store::open_read_only_audited` 对版本 29 返回 `UnsupportedVersion`。同版 Windows 新库使用版本 28。
3. 鸿蒙记录的类型为 `idea`，Windows 工作台识别 `org.morrow.idea`。不能通过复制数据库文件或修改版本号解决上述差异。

## 卡片级验证

用鸿蒙只读审计入口核验快照签名链并读取记录，未封存计数为零。将原始记录逐字节交给 Windows 的 `CardRecord::decode`、`tasks_v2` 和 `query_v2`，四种筛选均命中预期卡片。

| 卡片 | Windows 读回结果 |
| --- | --- |
| V248CardColor | 修订 2，已收藏，正文为空，ARGB 为 `0xff9d87d4` |
| WinV129Legacy | 修订 5，同名待办顺序和 ID 保留，第一条已完成，第二条未完成 |
| WinV129Project | 已收藏，两个待办及 1 个附件关联完好 |
| WinV129Recycled | 保留删除状态 |

在一个新建的 Windows 测试库中使用 Windows 类型和新的签名身份，写入相同的属性字节和附件，再通过 Windows 自带的备份和恢复入口重新打开。四张卡片属性逐一相等，修订均从 1 开始。附件为 3,145,745 字节，SHA-256 为 `2f4e681efaa4fd0c2459214949b741ea2070ae808f14b10bacc9ec61df8aa771`。未迁移原签名历史，未打开 Windows 图形界面，未交付可直接转换任意资料库的工具。

本机证据位于 `hmos/.build/v250-windows-reverse/`。可核对 `hmos-verified.log`、`test3.log`、`verify.log` 和 `receipt.json`。清单 SHA-256 为 `b777ea3e083549246a632a6f6b46027364beefe93df7e6cdd591fa3b7cffd055`。未提交备份、数据库、密钥或测试库。

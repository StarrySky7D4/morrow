# v74 随身听文件夹导入

2026-12-02 调试版为 `0.1.0-hmos-dev.64` / `1000064`。随身听播放列表提供「导入音乐文件夹」。系统授予目录访问后，读取当前目录的直接子文件，按不区分大小写的主文件名为音频配对 LRC。可用的 LRC 优先于音频内嵌歌词。无效、超限或存在多个同名候选时，音频仍可使用原有歌词来源。[Windows 同目录歌词读取源码](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/music/track_metadata_native.dart#L34-L59)

入口跟随系统的目录选择能力。每批选一个本地目录，目录上限为 512 个条目，最多导入 20 首，配对的 LRC 沿用 48 KiB 限额。目录路径用于列出文件名，打开文件使用该次选择授权下的文档 URI。读取后的音频与歌词沿用原曲库的摘要、导入登记和恢复流程。[HarmonyOS 文件选择器](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/select-user-file/) · [HarmonyOS 文件读写接口](https://developer.huawei.com/consumer/en/doc/harmonyos-references/js-apis-file-fs/)

## 模拟器验证

- Pura X View2 和 TripleFold 安装同一份 dev.64 调试包并读回版本 `1000064`。两台设备都经系统文管的「多选」及勾选确认授权同一个测试目录。测试目录使用独立上一级，以便确认时只选择该目录。
- 两台设备各新增两首测试曲目。带中文、空格及 `#` 的曲目读回大小写不同的同名 UTF-8 LRC，两行正文和时间戳完整，来源显示「歌词文件」。另一首的 LRC 编码损坏，歌词面板仍显示「音频内嵌」及原文。
- 两台设备都结束进程并重新打开。重新查看配对曲目时，曲目身份、歌词来源及两行原文一致。Pura X View2 还验证了取消选择后播放列表未新增测试曲目。
- 两台模拟器均为 x86_64。验证使用本地文档目录，ARM64 真机运行及正式签名待验。

## 构建与回归

- 66 个测试文件共 1,431 项通过，186 个实读输入前后摘要一致。新增场景覆盖回到前台才读目录、直接子文件匹配、无效和歧义歌词回退、取消、设备能力及批量上限。
- 双 ABI 未签名调试包 `dev64-folder-import.hap` 为 32,978,603 字节，SHA-256 `7698B9CA4505B24EC0976A8FBB1F8496B1A6058C9868F88FF4ED0271570482A0`。包内四个原生共享库与 dev.63 逐字节一致。构建日志、模拟器截图和回执保存在本地 `hmos/.build/v74-folder-import/`。

# v169 / dev159 系统音频批量关联

2026-12-04 · `0.1.0-hmos-dev.159` · `1000159` · `codex/ArkTsUI`

## 实现

随身听的「按文件名批量关联」菜单提供「浏览文件」和「从系统音频选择」。系统音频入口使用 `AudioViewPicker`，批量上限仍是 20。浏览文件可同时选择同名 LRC，为原曲单中缺少可用歌词的曲目补充歌词。两个入口均按完整文件名找唯一匹配，原件校验、导入回执和曲库写入沿用同一套 Rust 事务。[鸿蒙文件选择指南](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/select-user-file/)

曲库为空且本批匹配了 Windows 上次选中的曲目时，先关联该曲。Rust 会把其余曲目插回原序，保留当前选曲。导入结束后需要用户点播放。已有选曲的曲库继续保留当前曲目。[Windows 随身听选曲初始化](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/music/music_controller.dart#L168-L191) · [Windows 随身听当前曲目](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/music/music_controller.dart#L208-L215)

## 宽屏原问题

v168 宽屏系统文件选择器提前返回时，同一时段的故障记录显示系统进程 `com.huawei.hmos.filemanager:sysPicker/filePicker` 在 `libarkdata_db_core.z.so` 中触发 `SIGBUS (BUS_ADRERR)`。保留了故障记录的头部和原始验证日志。系统音频入口提供独立的选择界面，原文件选择器的系统故障仍待解决。

## 模拟器复测

两台 API 26 x86_64 模拟器分别导入同一 Windows 审计快照到独立资料库。单次选择三份 WAV，依次勾选原第二首、一个不同名文件和原第一首。

| 屏幕 | 选择入口 | 实测结果 |
| --- | --- | --- |
| 窄屏，1320 × 2232 | 浏览文件，使用系统文件管理器多选 | 保存两首匹配曲目，提示跳过其他文件。首次脚本回读时滚动定位失准。调整滚动位置后，在原测试库重启复查通过。 |
| 宽屏，3184 × 2232 | 从系统音频选择 | 保存两首匹配曲目，提示跳过其他文件。重启复查通过。 |

重启后，两台的曲序均为 `Recovered First`、`Recovered Second`。歌词弹窗直接打开 Windows 上次选中的第二首，显示原快照的两行 LRC。歌词显示开关保持开启，联网补全保持关闭。点播放后进入第二首的播放状态。

Windows 样本 SHA-256 为 `f5a27ec5367db2f3ef28c6a0c8793a3a391ea39c54f5a03d7c6d836ce4274b0e`。本地布局、截图、故障头部和运行日志位于 `hmos/.build/v169-picker-source/`。物理扬声器输出、ARM64 实机和正式签名待验证。

## 构建与回归

ArkTS 模型与工具测试 1,597 项通过。回归覆盖系统音频选择上限、原选曲恢复、已有选曲保留，以及导入时不自动播放。

标准包和隔离包各核对 167 个构建输入。两种架构沿用 v168 的 Rust 库，已核对静态库摘要一致。

| API 26 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 73,147,058 | `36dfd7972da15d4d6db6ad821731e30d5406f77c82f22dc0a39e745057edc2c3` |
| x86_64 隔离测试 HAP | 43,816,606 | `a7b1a0c4e72a7760383cd7a34b9ce84213b52bc3e7fef0cefb4d25c6129748e2` |

# v77 随身听歌词弹窗

2026-12-02 调试版为 `0.1.0-hmos-dev.67` / `1000067`。歌词全文和查找窗口共用工作台的玻璃材质、标题区、遮罩和开关动效。两处弹窗外宽上限为 460 vp，左右各留 24 vp 内边距。歌词显示曲名、来源和可选中的完整正文。查找窗口预填当前曲目，在同一滚动区域显示输入与候选，并将取消和搜索按钮放在底部。[Flutter 歌词全文](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/music/music_panel.dart#L196-L226) · [Flutter 查找歌词](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/music/lyrics_dialog.dart#L50-L127) · [Flutter 工作台弹窗](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/appearance.dart#L729-L870)

查找期间页面随软键盘调整可用高度，退出时恢复原有避让模式。取消查找立即撤销在途请求，淡出期间继续显示原表单。首个候选在取消时向尚未移除的表单传入空值，触发 ArkTS 异常。最终包在移除前始终向表单提供有效数据，已复测关闭后重开。[HarmonyOS 键盘避让](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-universal-attributes-expand-safe-area/)

## 模拟器验证

| 场景 | Pura X View2 | TripleFold |
| --- | --- | --- |
| 弹窗宽度 | 400 vp | 460 vp |
| 歌词全文 | 读回同一测试曲目的两行带时间戳歌词及来源。顶部、底部和窗外关闭均返回随身听 | 同左 |
| 查找窗口 | 曲名预填，取消、右上角关闭及 Esc 返回。反复打开后仍指向原测试曲目 | 同左 |
| 软键盘 | 键盘弹起后搜索与取消按钮在键盘上方。系统返回先收起键盘，重新打开键盘后可直接取消 | 系统输入法首次启用弹出隐私授权界面，本轮未执行软键盘验证 |
| 在线查询 | 编辑歌名和歌手，提交后 LRCLIB 返回 5 个可见候选。取消后重新打开恢复原曲目预填 | 本轮未执行在线查询 |

两台设备均为 API 26 x86_64 模拟器，安装最终包并读回 `1000067`。本轮在线查询验证到候选返回和取消，沿用原有选中候选后写入 Rust 曲库的路径。ARM64 真机和正式签名待验证。

## 构建与回归

- 66 个测试文件共 1,440 项通过。187 个实读输入的长度和摘要与最终工作树一致。新增覆盖查找退出期间的查询取消、键盘避让恢复和编辑后的查询参数。
- 双 ABI 未签名调试包 `dev67-lyrics-dialogs-final.hap` 为 33,026,379 字节，SHA-256 `6CAFE4B2658AC9F0EFE25AB6BAE429FFD9841173CC8715588115D660D291F9A4`。四个原生共享库与 dev.66 逐字节一致。安装回执、截图、布局、首次故障和最终复测日志位于本地 `hmos/.build/v77-lyrics-dialogs/`。

## 附件容量核对

固定 Windows 基线的 Flutter 前端预检使用 200 MiB。Windows 和 HMOS 的版本化草稿暂存各自按 64 MiB 校验附件及暂存总量。本轮容量核对采用实际版本化保存路径。[Flutter 前端预检上限](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/attachments/attachment.dart#L25-L29) · [Windows Rust 草稿暂存上限](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/workbench_host/src/editor_draft_staging.rs#L26-L32)

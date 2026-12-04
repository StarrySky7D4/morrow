# v160 / dev150 附件格式与播放回退

2026-12-04 · `0.1.0-hmos-dev.150` · `1000150` · `codex/ArkTsUI`

## 实现

- 按 Windows Flutter 的视频与标准音频后缀补齐附件分类，包括 M4V、Opus、APE、AIFF 和 AU。旧版按普通文件保存的相应附件，在显示时按文件名进入媒体预览，读回仍绑定原卡片修订、附件身份和摘要。[Flutter 附件分类](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/attachment.dart#L103-L123) · [Flutter 标准音频后缀](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/music/audio_formats.dart#L1-L21)
- 已核验的媒体出现解码失败后，预览可请求通过默认应用打开。先关闭原播放器及其临时文件，再按原修订生成系统只读副本。继续使用现有 Rust 文件流、草稿 pin 和导出接口。[鸿蒙 AVPlayer](https://developer.huawei.com/consumer/en/doc/harmonyos-references/arkts-apis-media-avplayer/)
- Windows 的版本化草稿附件导入和鸿蒙继续使用 64 MiB 的暂存边界。Flutter 无版本草稿所有者时使用的 200 MiB 文件上限属于另一条导入路径。[Flutter 导入分支](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6000-L6036) · [Windows 草稿附件暂存](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/workbench_host/src/editor_draft_staging.rs#L25-L34)

## 模拟器对照

- 在 API 26 宽屏 5557 用 v159 从系统选择器导入测试 M4V 和 AU。保存后两份附件均显示普通文件打开操作。覆盖安装 v160 后，在原卡片上打开同一对附件，M4V 进度推进并停在 1,230 ms，AU 进入可播放状态。
- 从原卡片将 M4V 导出至系统选择器的「我的手机」根目录。保存前该路径没有同名文件，保存后读取到 482,830 字节，SHA-256 `3d86f67dadbfc8246ca2521272c38f9efaa2d2dac90a6a2c41f9af57ed818748` 与导入文件一致。
- 在 API 26 窄屏 5555 从系统选择器导入 M4V 并保留草稿。重启应用后恢复同一草稿和附件，视频进度推进并停在 1,425 ms。首次脚本点击了尚未展开的播放控件，复测先展开控制区，再读取进度和暂停值。
- 另用故意损坏的 WMA 触发编解码错误。「使用默认应用打开」关闭原预览并进入系统选择界面，模拟器显示「暂无可用打开方式」。取消系统提示后回到原编辑器。

## 构建

- 1,586 项模型及工具测试通过，覆盖视频及音频后缀、旧附件的显示分类、播放器释放和失效操作拦截。标准包与隔离包各核对 166 项源码和构建输入。标准包包含 ARM64 和 x86_64，两架构的 Rust 静态库与 v159 的 SHA-256 一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,872,644 | `ae275efc1a82c1aa7c2db53c10631935515a06db1d163fdd40a64c738280c738` |
| x86_64 隔离测试 HAP | 44,394,833 | `2a5d8ff1e7e6a0c81fb5c80830cdbd8f474a813851235b314d90319c0b1b3d26` |

实体设备、可用第三方播放器的交接及正式签名待验证。

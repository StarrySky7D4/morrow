# v193 / dev183 随身听底栏语言与窄屏补测

2026-12-10 · `0.1.0-hmos-dev.183` · `1000183` · `codex/ArkTsUI` · 基线 `0e84c02d`

## 底栏歌词

底栏在显示时按界面语言组合曲名、歌词和状态。没有歌词、无时间轴及歌词待读取各使用对应文案。歌词正文和曲名保留原文。底栏按钮按下一次点击的效果读出「底部显示提示语」或「底部显示歌词」。[Flutter 底栏](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/little_tips.dart#L149-L200) · [Flutter 歌词状态](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/music/music_controller.dart#L216-L229)

宽屏 v192 在英语界面播放测试曲目时，底栏显示 `♪ HMOS192AfterLarge · 暂无歌词`。窄屏 v193 在日语界面播放同名测试曲目时，显示 `♪ HMOS192AfterLarge · 歌詞なし`。

宽屏 v193 第一轮短音频在切换时自然播放到下一首，记录了英语文案。用 150 秒的合成曲目复测后，播放中从中文切换到英语，底栏由 `♪ HMOS193LocaleLive · 暂无歌词` 更新为 `♪ HMOS193LocaleLive · No lyrics`。曲目身份一致，测试期间连续播放。

## 窄屏批量导入

1320 × 2232 的 API 26 x86_64 模拟器使用已安装的 v192 隔离包，从本机根目录进入专用测试目录。通过系统选择器一次提交三首音频、有效 LRC、超限 LRC 和含 BOM 的空白 LRC。三首入库，重启后曲目 ID 一致，有效歌词逐字符读回。此前的 Download 路径测试停在目录导航，原日志保留。[v192 首轮验证](../v192/validation.md)

## 构建与回归

1,634 项 ArkTS 模型和工具测试通过。底栏用例覆盖九种语言、无时间轴状态、待加载状态及歌词原文保留。标准包和隔离包各完整执行 34 个 API 26 构建任务。172 项应用构建输入及 410 项原生输入与 Git 索引一致，复用 v192 的双架构 Rust 静态库。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准包 | 73,514,671 | `de4a7888d0ac0cff44cf8af4109fc58a11b7cdff87b479131168583fce560769` |
| x86_64 隔离测试包 | 44,151,785 | `b1bf54066a3daf09883fd3681e4cc5ce45a43fb5b1fc20badc230212d942c255` |

ARM64 真机待验证。版本回执和模拟器操作记录位于 `hmos/.build/v193-narrow-picker/`。

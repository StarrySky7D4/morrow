# v171 / dev161 附件全屏与视频播放唤醒

2026-12-04 · `0.1.0-hmos-dev.161` · `1000161` · `codex/ArkTsUI`

## 实现

- Flutter 的附件弹窗使用 `media_kit_video` 2.0.1。全屏路由复用原播放控制器并以视频为整个路由的内容。鸿蒙移除全屏时的弹窗标题和底栏，让画布贴合窗口并保持视频比例。原播放器和画面组件在两种尺寸之间持续使用。系统返回与播放器按钮均可退出全屏。窗口恢复失败时有独立的重试入口。[Flutter 附件预览](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/attachment_view.dart#L175-L218) · [media_kit 全屏路由](https://github.com/media-kit/media-kit/blob/main/media_kit_video/lib/media_kit_video_controls/src/controls/methods/fullscreen.dart)
- 参照 Flutter 播放期间的唤醒行为，鸿蒙仅在当前窗口前台播放可见视频时设置屏幕常亮。暂停、结束、退出或退到后台会恢复该窗口先前的设置。应用遵循鸿蒙对纯音频播放的息屏策略。附件原件读回继续使用原 Rust 校验及临时文件管理。[media_kit Video API](https://pub.dev/documentation/media_kit_video/latest/media_kit_video/Video-class.html) · [鸿蒙窗口 API](https://developer.huawei.com/consumer/en/doc/harmonyos-references/arkts-apis-window-window/)

## 模拟器对照

两个 API 26 x86_64 模拟器使用同一份 Windows 审计快照，包含一张 18 秒视频附件卡片和一张 WAV 附件卡片。快照 SHA-256 为 `5f0fc91e6239f850eb186e4ab4eb89aefea3d820d2460dde9977418894a40407`。

| 场景 | 窄屏 5555 | 宽屏 5557 |
| --- | --- | --- |
| v170 播放中的屏幕唤醒锁数 | 0 | 0 |
| v171 窗口播放、进入全屏、系统返回后的进度 | 847 → 3,807 → 5,553 ms | 788 → 3,270 → 4,628 ms |
| v171 全屏视频画布 | 2,232 × 1,320 px | 3,183 × 2,231 px |
| v171 暂停及播放器内按钮退出全屏后的进度 | 9,486 ms | 8,364 ms |
| v171 退到桌面再回到预览后的暂停进度 | 1,157 ms | 1,720 ms |
| v171 自然播完的进度 | 18,000 ms | 18,000 ms |

两个设备均在视频播放时观察到对应窗口的一个屏幕唤醒锁。同一把锁贯穿全屏切换。暂停、退到桌面、自然播完和纯音频播放阶段的屏幕唤醒锁数均为零。播放中直接关闭预览也会释放该锁并返回原卡片。全屏截图核对了画面比例、黑色留边和弹窗标题及底栏的移除。本地截图、布局树和电源状态记录保存在 `hmos/.build/v171-attachment-playback/`。

## 构建

ArkTS 模型与工具测试 1,605 项通过，其中全屏、播放、弹窗和相关界面专项通过 89 项。标准和隔离调试包各核对 167 项实际构建输入。ARM64 与 x86_64 Rust 静态库沿用 v170 对应产物。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 73,174,897 | `9bcb9d0f8406bbf8e3a31e002ab057d2cb633404021cf4f8f2db974f6849550a` |
| x86_64 隔离测试 HAP | 43,844,445 | `af0300fadc4adb2f2abcb87ecd188439a238410fb5099d494854e6b1dfbd26a4` |

实体设备的实际息屏时序、ARM64 实机运行及正式签名待验。

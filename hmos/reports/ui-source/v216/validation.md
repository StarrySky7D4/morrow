# v216 / dev206 设置和随身听开关

2026-12-11 · `0.1.0-hmos-dev.206` · `1000206` · `codex/ArkTsUI`

## Flutter 对照

- 液体玻璃、背景声音、组件自定义材质、主题材质覆盖以及随身听的两项歌词偏好共用开关。轨道为 52 × 32 vp，触控区域为 60 × 48 vp。新拟态复用现有材质绘制凹槽，工业风和粗野主义复用应用图标字体绘制电源和方块图标。扁平风使用鸿蒙应用的主题色。 [Flutter 共用开关](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/neumorphic_controls.dart#L927-L1234) · [Flutter 实验风格](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/experimental_controls.dart#L94-L124)
- ArkUI 原生 Toggle 处理焦点、输入和辅助功能状态。开关绘制以父组件确认的值为准，随身听仍使用既有 Rust 写入路径。带标题的设置项可点按文字区域。原生开关拖动期间暂时隐藏装饰图标，松开后按当前值重新显示。 [ArkUI Toggle](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-basic-components-toggle/) · [Flutter 随身听](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/music/music_panel.dart#L419-L579)

## 模拟器复测

在 1320 × 2232 的 5555 和 3184 × 2232 的 5557 上对照 dev205 与 dev206 的隔离包。画布开关从 36 × 20 vp 调整为 52 × 32 vp，dev206 两个密度下分别测得 156 × 96 和 150 × 92 像素。两端均通过点按开关和标题切换。截图对照覆盖扁平开启和关闭、新拟态凹槽以及工业风的电源图标。窄屏用横向拖动开启新拟态开关，宽屏用 Tab 聚焦并以空格开启。两端均将画布开关恢复为关闭。

窄屏点按「首页引导」的自定义材质标题后开关变为开启。材质来源改为「搜索框」后开关禁用，点按保持当前值。取消草稿后列表读回「跟随主题」。宽屏在空曲库中开启自动联网补全歌词，完全重启后读回开启并恢复原值。空曲库只验证偏好写入与读回。

窄屏首次安装收到系统空间不足错误 `9568288`。从模拟器临时目录回收五份与本机留档 SHA-256 一致的截图副本，`/data` 可用量增加 8,512 KiB，重试安装成功。原始日志和截图位于本机 `hmos/.build/v216-styled-switches/`。

## 构建与回归

- 1,668 项 ArkTS 与工具测试通过，新增用例覆盖七种风格的描边几何、新拟态禁用衰减和未确认值回退。
- 验证 184 项应用构建输入与两套 HAP 的版本号、包名和架构。核对 413 项原生输入与 Git 索引一致，两种架构均复用 dev205 的 Rust 静态库。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准双 ABI | 74,583,090 | `bc24dae62f7d6a92503dd589e379d0d6fd92e6213f480341b176b28a67b6368d` |
| x86_64 隔离测试包 | 45,020,728 | `bcdaeffaababf341dc02d10841eb7f240bb5fb9a3aa9b780d7aec5ffe112c8fc` |

主题覆盖、背景声音、播放时的底栏歌词开关和签名 ARM64 真机仍待运行验证。

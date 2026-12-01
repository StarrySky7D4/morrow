# v50 详情、编辑器和网络素材弹层

2026-12-02 的 HMOS 调试版为 `0.1.0-hmos-dev.40` / `1000040`。按 Windows test.58 的 `StudioDialog` 统一详情、编辑器和网络素材弹层的标题区、玻璃圆角与边线。窗口左右各预留 20 vp，详情与网络素材宽度上限为 460 vp，编辑器为 820 vp。遮罩使用黑色，纹理画布的遮罩不透明度为 12%，其余画布为 20%。[Flutter 弹层与遮罩](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/appearance.dart#L727-L871) · [Flutter 编辑器](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L6264-L6291) · [Flutter 网络素材](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/media/texture_link_dialog.dart)

标题输入框在未聚焦时使用主题分隔线颜色，聚焦时使用强调色。编辑器的聚焦更新绑定到当前编辑器实例。Esc 调用既有的顶层关闭流程，编辑器沿用草稿保存和关闭前的检查。[Flutter 输入主题](https://github.com/StarrySky7D4/morrow/blob/0d4789e4485f8c90247efe60ef1f2ff7c7dd31de/lib/main.dart#L607-L623)

## 模拟器验证

| 场景 | 观测 |
| --- | --- |
| 440 vp 卡片详情 | Pura X View2 1320×2232 px。打开同一张卡，dev.39 弹层左右边界为 x=36 和 1284，dev.40 为 x=60 和 1260。标题、正文表格和底部操作区可见。按 Esc 返回工作台。 |
| 440 vp 编辑器 | 新建空白测试草稿，标题输入框上沿 520 个采样像素的平均 RGB 从 `[118,98,186]` 变为 `[224.100,222.317,226.867]`。按 Esc 保留草稿并返回。通过原入口恢复并放弃这条测试草稿，逐项核对四条原有草稿标识。 |
| 440 vp 网络素材 | 空地址提交后，表单显示校验提示。按 Esc 返回纹理设置。弹层打开时，画布同一处 2400 个像素的平均 RGB 从 dev.39 的 `[147.798,146.743,159.798]` 变为 dev.40 的 `[218.430,217.420,220.503]`。两轮打开前同区域像素均值相同。复验后恢复默认画布。 |
| 1107 vp 三折叠屏 | 3184×2232 px。采集概览、灵感收件箱、小项目、实验室、收藏和回收站画面。新建编辑器的实际宽度为 2358 px，对应 820 vp。通过确认弹层放弃空白测试草稿。 |

两台设备均为 HarmonyOS 7.0.0.106 SP1、API26 x86_64。原图、布局、采样及探测日志位于本地 `hmos/.build/v50-studio-dialogs/`。宽屏使用空工作区，实卡详情运行验证在窄屏完成。弹层开合动画、背景折射、其他主题下逐页边线和 ARM64 真机仍待验证。当前背景模糊使用 SDK 提供的 ArkUI 效果。[ArkUI 背景模糊](https://developer.huawei.com/consumer/en/doc/harmonyos-references/capi-native-node-h-nodeattributetype-animator/)

## 构建与回归

- 1373/1373 项回归通过，62 个测试文件，194 项输入执行前后摘要一致。新增检查覆盖弹层尺寸及遮罩、当前编辑器的标题焦点，以及 Esc 对前台弹层和组件菜单的处理。
- 首次构建的共用容器回调不符合 ArkTS 的界面语法。改用共用样式后完成 API26 调试构建并安装于两个模拟器。未签名文件 `dev40-candidate.hap` 为 32,245,116 字节，SHA-256 为 `7612695E3F82882D9F484453E1B2AC2105495FD8643768DE0E3F57EB49C3A8A8`。
- 复用 v43 的 Rust 静态库。ARM64 SHA-256 为 `6CFE381E00BC54B2CEAA81EE0383E72F64903D98DC3728CFDCBEF4EC16016F52`，x86_64 SHA-256 为 `64C22415B028847211D96DAD35DF222CB71A50F7694FA8C94C937D418DD02868`。

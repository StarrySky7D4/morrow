# v170 / dev160 玻璃浮层触摸与双指缩放

2026-12-04 · `0.1.0-hmos-dev.160` · `1000160` · `codex/ArkTsUI`

## 实现

Flutter 从玻璃面板接收交互事件，在内容上方绘制边光。鸿蒙让共用边光浮层的最外层参与透传触摸，保留 v166 的前景绘制次序及圆角尺寸。全屏媒体用空浮层。[Flutter 玻璃绘制](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/liquid_glass.dart#L244-L296) · [ArkUI 浮层](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-universal-attributes-overlay/)

图片附件的双指缩放沿用 100% 至 250% 的有效区间。ArkUI 从最近的缩放比例与时间估计释放速度，按 Flutter 的摩擦终点和减速曲线续播，逐帧围绕释放焦点调整位置。复位、新手势、减少动态效果、退出或失去前台会结束惯性。读回和校验原件沿用 Rust 附件接口。[Windows 图片预览](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/attachment_view.dart#L175-L216) · [Flutter 缩放释放](https://github.com/flutter/flutter/blob/3.41.0/packages/flutter/lib/src/widgets/interactive_viewer.dart#L796-L818) · [Flutter 速度采样](https://github.com/flutter/flutter/blob/3.41.0/packages/flutter/lib/src/gestures/velocity_tracker.dart)

## 模拟器验证

在 API 26 x86_64 窄屏（1320 × 2232）和宽屏（3184 × 2232）模拟器中，向独立资料库导入由 Windows 审计接口生成的图片备份。v169 能解码同一附件，点击放大和双指张开后仍显示 100%。在同一资料库安装 v170，两个设备均能从 100% 点按到 125%，点复位及关闭后重新打开均回到 100%。

用 160 毫秒完成双指轨迹，比较立即松手和停驻 180 毫秒再松手。两组每个触点的位置相差最多 1 个物理像素。表中为立即松手后首帧到画面停稳时的网格比例变化。

| 屏幕 | 张开放大 | 捏合缩小 | 估算焦点最大位移 |
| --- | ---: | ---: | ---: |
| 窄屏 | +0.937% | −0.153% | 0.27 px |
| 宽屏 | +1.302% | −0.339% | 0.18 px |

停驻后松手的各组截图均未测得标记位移。快速松手的后两帧标记位置一致。设备证据覆盖两个屏幕的图片预览和输入，实体多指设备、ARM64 运行与正式签名待验。

备份 SHA-256 为 `5ccd496a81423155951171c6c8bbacbc1f1db708318c4dd1463396d1c96e9848`，图像原件为 `fbc1b3cc7b1929f53018b75f545579dbc97df9573a794e7d603f4215ec5f94ca`。原始输入、布局、截图与 `pixel-evidence.json` 位于本地 `hmos/.build/v170-pinch-release/`。

## 构建与自动测试

ArkTS 模型与工具测试 1,600 项通过，其中边光与图片手势专项 68 项。覆盖松手速度、双向惯性、焦点和边界、手势接管、减少动态效果及浮层触摸配置。

标准包和隔离包各核对 167 个构建输入。ARM64 和 x86_64 Rust 静态库沿用 v169，已核对对应摘要。

| API 26 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 73,163,149 | `8ac7759537ed5947d348177d4ff5b8eea71d83a4dfa2a5d1c93181b208b41e1f` |
| x86_64 隔离测试 HAP | 43,832,697 | `0bc23814c7aeeccfce2def7352de2bd2c9e981bd7cc5815228e46cbbc1848960` |

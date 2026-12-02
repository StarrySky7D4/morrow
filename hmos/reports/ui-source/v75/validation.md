# v75 图片滚轮缩放与惯性平移

2026-12-02 调试版为 `0.1.0-hmos-dev.65` / `1000065`。附件图片预览使用鼠标位置作为滚轮缩放的锚点。快速拖动松手后，使用 Flutter 的平移摩擦系数和减速曲线。缩放沿用原有 100% 至 250% 范围，平移逐帧限制在图像布局边界内。预览退出、失去前台、重新操作或减少动态效果时停止惯性。原件校验和附件读取沿用现有 Rust 路径。[Windows 附件预览源码](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/attachments/attachment_view.dart#L173-L216) · [Flutter 指针缩放](https://api.flutter.dev/flutter/widgets/InteractiveViewer/scaleFactor.html) · [Flutter 释放摩擦系数](https://api.flutter.dev/flutter/widgets/InteractiveViewer/interactionEndFrictionCoefficient.html) · [HarmonyOS 轴事件](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-universal-events-axis/)

## 模拟器验证

两台模拟器均安装并读回 `1000065`。通过编辑器的系统文件选择器导入标记测试图，打开经过完整校验的图片预览。

| 场景 | Pura X View2 | TripleFold |
| --- | --- | --- |
| 滚轮在图内放大后反向回到 100% | 指针下标记偏移 1.97 px | 指针下标记偏移 0.99 px |
| 200% 下快速横向拖动并释放 | 两张松手后截图间继续移动 178 px，随后停稳 | 两张松手后截图间继续移动约 169 px，随后停稳 |
| 双指张开、收拢、复位 | 100% → 183% → 118% → 100% | 100% → 185% → 119% → 100% |
| 关闭后重新打开同一张图片 | 解码成功并从 100% 开始 | 解码成功并从 100% 开始 |

滚轮移到图外时，两台设备的比例均保持。反向滚轮和复位后的标记位置均与初始截图一致。滚轮和手势由模拟器输入注入完成。实体输入设备、ARM64 运行及正式签名待验证。

## 构建与回归

- 66 个测试文件共 1,435 项通过，186 个实读输入的摘要一致。新增用例覆盖鼠标锚点、摩擦终点和边界、后续手势接管、前后台及减少动态效果。
- 双 ABI 未签名调试包 `dev65-image-navigation.hap` 为 32,995,724 字节，SHA-256 `75C386628608B2FA62C2F883BC9F64660588888AD397976BC863BC8FDB0E4017`。包内四个原生共享库与 dev.64 逐字节一致。截图、标记坐标、设备回执和构建日志位于本地 `hmos/.build/v75-image-navigation/`。

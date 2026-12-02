# v62 卡片附件摘要和收藏缩略图

2026-12-02 的调试版为 `0.1.0-hmos-dev.52` / `1000052`。概览卡片显示附件数量和首个附件名，收件箱、项目、实验室、收藏及回收站显示单行附件提示。收藏的 56 vp 缩略图采用保存顺序中的第一张图片或 GIF，并等比裁切填满方框。纯文本、普通文件和图片加载失败时各有对应图标。[Flutter 概览卡片](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L2746) · [Flutter 分区卡片](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/pages/workspace_pages.dart#L164)

收藏卡片可见时才请求封面。通过既有 Rust 附件读取接口核对卡片修订、附件身份和原件内容，预览再核对长度和摘要。可见封面的原件临时缓存沿用 200 MiB 额度，正文内嵌图和详情预览各有原额度。缩略图跟随页面、筛选及当前修订更新。

导入验证首先复现点按触发遮罩关闭。弹层按可见面板控制内外点按，编辑器装饰边缘移到输入控件后方，导入按钮边框沿用圆角。最终包通过系统文件选择器将文本、PNG 和 GIF 依次保存到同一张测试卡。[ArkUI 触摸测试](https://github.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-universal-attributes-hit-test-behavior.md)

## 模拟器

| 场景 | 最终调试包结果 |
| --- | --- |
| Pura X View2 导入、保存与 PNG 裁切 | 系统文件选择器依次导入 TXT、宽幅 PNG 和 GIF。保存后，收藏卡片显示「3 个附件 · HMOS-v62-note.txt」，缩略图选择排在首个文本附件之后的 PNG。截图中正方形的九个采样点均匹配原图中央颜色。 |
| Pura X View2 分区摘要和可见性 | 筛选隐藏测试卡后，当前预览目录由一个降为零。概览读回「附件 3 · HMOS-v62-note.txt」，收件箱读回「3 个附件 · HMOS-v62-note.txt」。返回收藏后，同一卡片以新的预览目录重新显示缩略图。 |
| Pura X View2 更换缩略图 | 移除 PNG 并保存后，同一卡片显示「2 个附件 · HMOS-v62-note.txt」。旧预览目录释放，剩下的 GIF 成为缩略图，连续截图采样观察到两个不同颜色的动画帧。 |
| Pura X View2 损坏图片与弹层点按 | 将 GIF 换成无法解码的 PNG 后，附件摘要保留，收藏封面回到相册图标，预览目录释放。点击编辑器内的空白处保持打开，点击面板外的遮罩关闭编辑器。 |
| TripleFold 升级 | 安装同一调试包，读回 `1000052`，工作台启动成功。 |

两台均为 API26 x86_64 模拟器。宽屏缩略图矩阵、其他图像编码和 ARM64 运行待设备验证。

## 构建与回归

- API26 未签名双 ABI 调试包 `dev52-final.hap` 为 32,832,807 字节，SHA-256 `932A15A9EDDD9EE86E7C4F7CF996A4C1737FE0637271FFF0E3B167951EBD9CC7`。包内四个原生库与 v61 逐字节一致。
- 1,411 项 ArkTS 和工具检查通过，65 个测试文件，204 项运行输入前后哈希一致。两个摘要模板和 Flutter 九语目录的 18 项对应值一致。新增验证覆盖首个图片选择、文件名原样代入、可见封面的预算、摘要不符拒绝和迟到回执清理。
- 运行日志、布局、像素采样、截图和调试包位于 `hmos/.build/v62-card-attachments/`。

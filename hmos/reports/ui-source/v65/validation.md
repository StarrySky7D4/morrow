# v65 正文和附件布局

2026-12-02 调试版 `0.1.0-hmos-dev.55` / `1000055`。卡片详情与编辑器预览共用 Markdown 布局。表格列等宽，单元格填满同一行的高度，相邻单元格之间只画一道边线。常见短表填满正文宽度，多列表保留每列至少 96 vp 并支持横向滚动。图片保留在前后文字之间，使用独立图片控件。[Flutter Markdown 正文](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/content/idea_markdown.dart#L19-L100) · [ArkUI Flex 布局](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/arkts-layout-development-flex-layout/)

详情把附件放在正文之下。详情和草稿共用附件行，可点击图标或文件名预览，另存及草稿移除各用自己的按钮。大小标签跟随 Flutter 的 KB 和 MB 显示规则。普通文件预览继续走 HMOS 系统预览，正文图片及媒体继续使用既有的原件校验和清理逻辑。[Flutter 附件行](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/attachments/attachment_view.dart#L41-L127) · [Flutter 详情布局](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L4918) · [Flutter 附件大小](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/attachments/attachment.dart)

## 构建与回归

- ArkTS 及工具的 66 个测试文件共 1,419 项通过。新增检查覆盖混合文字和图片的投影顺序、样式保留，以及元数据和实际单元格数量不一致时的列计算。
- API26 未签名双 ABI 调试包 `dev55-final.hap` 为 32,882,508 字节，SHA-256 为 `BEB07C8524F179FAC0AE2A7D1B4C28454E14E057365A10579062A983469F9352`。与 dev.54 比较，两种 ABI 的四个原生共享库逐字节一致。
- Pura X View2 和 TripleFold 两台 API26 x86_64 模拟器均安装上述字节并读回 `1000055`，工作台均打开。TripleFold 的编辑输入停在小艺输入法首次使用提示，宽屏编辑器布局仍待运行验证。

## Pura X View2 界面验证

- 在同一个测试卡片中导入 PNG 和 TXT，从草稿文件名打开并关闭已校验的 PNG 预览。保存后按原卡片身份重新打开，从详情文件名重复验证。
- 编辑器预览和已保存详情均可在图片上方看到前半段正文，在图片下方看到后半段。详情三列各为 349 像素，长内容所在行的三列顶边和底边分别对齐。两处宽表都能横滑到第六列。
- 本轮设备验证覆盖图片附件、正文和表格。系统文档预览、另存、草稿附件移除与 ARM64 真机仍待复验。

构建日志、回归日志、布局和截图保存在本地 `hmos/.build/v65-content-layout/`。

# v114 / dev104 Codex 卡片附件读取

2026-12-03 · `0.1.0-hmos-dev.104` · `1000104` · `codex/ArkTsUI`

## 实现

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。模型读取卡片时取得附件名、长度和本轮引用编号，再用编号按需读附件。发送确认列出获批端点、模型、引用卡片和附件读取范围。[Flutter 附件引用](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_reference.dart) · [Flutter 附件解码](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_attachment.dart)
- Rust 沿用按卡片修订读取、长度与 SHA-256 核对。文本按 2,400 个 Unicode 标量分页，Office 读取 Open XML 或 OpenDocument 中的文本，累计展开上限为 64 MiB。图片及 PDF 使用同一校验产生的私有临时副本，释放后清理。设备提供 PDFKit 时，助手按页读取文字和图像，图像受已获批连接的请求预算约束。[鸿蒙 PDFKit](https://developer.huawei.com/consumer/en/doc/harmonyos-references/pdf-arkts-pdfservice/)
- 把图像结果分别编码为 Responses 工具输出和 Chat Completions 的图像消息。解码结束后再次核对卡片修订和附件身份，引用变更时返回范围内的错误说明，避免发送已变化的来源。
- 对齐 Rust 和 ArkTS 的 Unicode 标量计数，确保表情等补充字符完整留在分页内。窄屏引用搜索放在会话区顶部，键盘弹出时仍可编辑。

## 验证

- Rust 宿主 253 项通过，23 项默认忽略。新增 4 项覆盖 UTF-16、分页、压缩 Office、工作表和幻灯片顺序以及无效文档。ArkTS 界面与工具 1493 项通过，覆盖引用边界、UTF-16 代理对分页及两种接口的多模态封装。
- API 26 构建包含 ARM64 和 x86_64。核对构建副本中的 148 项应用输入和两种 Rust 静态库。标准调试包为 50,530,071 字节，SHA-256 为 `f0bed82c141e6f9d2a0f4330ab8f6831010c3bc744ec4a73fbb07c62c69bd035`。安装至 5557 模拟器，打开总览和草稿。
- 5555 模拟器在窄屏键盘弹出时选中测试卡片，经回环端点分别完成 Responses 和 Chat Completions 流程。取消确认无请求。每种接口实收四轮，依次核对卡片附件清单、UTF-16 首尾两页、压缩 DOCX 的中英文段落、PNG 原始字节和未引用附件的拒绝结果。回答重启后可见，服务端无重发。测试调试包 SHA-256 为 `4aa1114af87050d70617259f9996b9dd87f0b03d186e47ed52e680e940d4b5bf`。
- 5555 模拟器的诊断构建确认 PDFKit 能力返回 `false`，尝试调用公开构造器时 `pdfService` 缺失。正式代码在导出前返回设备能力提示。PDF 页面图像和真实 ARM64 设备仍待验收。

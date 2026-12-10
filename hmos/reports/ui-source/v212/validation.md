# v212 / dev202 应用内 Word 附件阅读

2026-12-11 · `0.1.0-hmos-dev.202` · `1000202` · `codex/ArkTsUI`

## Flutter 对照与实现

Windows test.58 的文件附件入口调用系统默认应用。两台鸿蒙模拟器在 dev201 上都对原有 DOCX 报告缺少默认应用。鸿蒙 Preview Kit 的文档明确标注模拟器的 Office 预览限制。 [Flutter 文件入口](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/attachment_view.dart) · [华为 Preview Kit](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/preview-introduction/)

dev202 将 `.docx` 的点按入口接到工作台现有的本地附件弹窗和富文本阅读组件。Rust 复用原 Office 包读取和已核验附件描述符的长度及摘要检查，按 Word 正文结构输出标题、段落、文字强调、列表、跨列表头及本地 PNG/JPEG 图片。阅读器按窗口重排，分段读入长文，支持滚动、前后翻页和复制当前部分。原附件类型和 ID 延续，另存、系统预览和默认打开继续可用。 [WordprocessingML 正文结构](https://learn.microsoft.com/en-us/office/open-xml/word/structure-of-a-wordprocessingml-document)

## 模拟器验证

- 5555 窄屏和 5557 宽屏从已有卡片按原附件 ID 打开 dev198 导入的两份 DOCX。默认应用仍报告没有匹配处理程序，返回详情后重新点按可继续在本地阅读。5555 同一张卡的 PDF 阅读和默认应用入口也通过复验。
- 两台设备均从系统选择器导入带标题、粗体、斜体、下划线、编号列表、合并表头和嵌入 PNG 的三行表格文档。草稿预览核对正文、表头和图片布局，截图采样确认两种预期颜色。保存并重启后，卡片及附件 ID 保持一致。两端读完首批 48 个内容块后继续翻页，再返回首页并跳到末段。剪贴板回读逐字符匹配末段的 11 行文字。
- 两端均通过系统另存取回 38,119 字节的原 DOCX，与各自导入文件逐字节一致。5557 的首轮改名操作受到系统输入法授权框影响，取消授权框后保留建议文件名，另存到 Documents 成功。早期返回详情后第一次未触发复开的记录和后续复验均已保留。
- 5557 安装前回收 34 张已在主机留有同 SHA-256 副本的模拟器临时截图。设备布局、截图、失败及复验日志、导出原件和产物在本机 `hmos/.build/v212-docx-reader`。

## 构建与验证边界

- Rust 289 项通过，23 项默认忽略。ArkTS 界面与工具 1,662 项通过。首轮界面测试的局部页面装载器漏载了新分组方法，随后使用完整方法集重跑通过。测试覆盖 Word 样式、嵌入图片、外部图片引用拒绝、长文档和表格续读、附件描述符校验及默认应用入口。
- 重新构建 ARM64 和 x86_64 Rust 静态库，核对 178 项应用输入及 411 项原生输入。下列均为未签名调试包。当前设备验证使用 API 26 x86_64。原 Word 页面版式、旧版 `.doc`、签名和 ARM64 真机运行仍待验证。

| HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准双 ABI | 74,278,100 | `e9ab6ff68f8eba3988f44d5e5dfa7e6d630b58d5b2ceaba1d1939df00ec7b4d9` |
| x86_64 隔离包 | 44,742,910 | `21f9ece89f559c109c121c85902d7515e3cb7adc863f6a0a423ff01217d21ec2` |

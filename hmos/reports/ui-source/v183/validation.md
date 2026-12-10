# v183 / dev173 HTML 剪贴板选区

2026-12-10 · `0.1.0-hmos-dev.173` · `1000173` · `codex/ArkTsUI` · 基线 `5ddbd071`

## 实现

- Windows Flutter 通过 `Formats.htmlText` 读取富文本。锁定版本 `super_clipboard 0.9.1` 的 Windows 解码器用 `StartFragment` 和 `EndFragment` 提取片段。HMOS 的 Rust 转换器从原始 UTF-8 字节核对边界，并保留解析表格、列表和行内样式所需的父元素。[Flutter 导入入口](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/clipboard_import.dart#L165-L179) · [Microsoft HTML Clipboard Format](https://learn.microsoft.com/en-us/windows/win32/dataxchg/html-clipboard-format)
- 普通 HTML 支持成对的片段注释。正文和独立的内嵌图片附件从选区生成，完整来源依旧通过原有的 Rust 校验和草稿附件流程保存。偏移越界或切开 UTF-8 字符时，正文可采用同一剪贴板记录提供的纯文本。

## 模拟器核对

- 独立 ArkTS 提供者把同一份 651 字节的 `CF_HTML` 写入系统剪贴板。窄屏 v182 的 `Ctrl+V` 实际插入了头字段、选区外文字和额外的表格行，并导入一张选区外的图片。
- v183 在窄屏 1320 × 2232 和宽屏 3184 × 2232 均只插入选中的两行两列。预览显示中文、emoji 和列结构，草稿保留一份 HTML 附件。两端保存并重启后，从原卡片读回完全相同的 Markdown。宽屏经系统保存对话框导出了原 HTML，651 字节逐字节相同，SHA-256 为 `ff0b7d5ea73c72ec312a41c5d4f319dff9d50bb69bff66a11a135acbc77b1c09`。
- 窄屏核对了只有片段注释的普通 HTML，以及将起始偏移放进中文 UTF-8 字节中间的输入。前者保留选中的表格，后者插入纯文本，两个草稿各保留一份原 HTML 附件。

## 自动检查与构建

- Rust 主机测试 282 项通过，23 项按原配置忽略。新增用例覆盖三种头字段换行、UTF-8 BOM、多字节文字、无上下文的 Windows 剪贴板缓冲区、UTF-16 普通 HTML、无效边界以及选中图片的来源哈希。
- ArkTS 模型测试 1,619 项通过。API 26 标准包与 x86_64 隔离包构建成功，分别核对 168 项项目输入。两个架构重新构建 Rust 静态库，共核对 410 项原生输入。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准包 | 73,348,835 | `dc1e02ebd55c7b90c43512a5077f3a60ccf104d39ee1084b61b5bf62b2716f63` |
| x86_64 隔离测试包 | 43,985,945 | `fe0f06e8d4775382b0a180a08c48b418f2ff1804ae94b6a15cfb355738f0c27e` |

截图、导出副本和验证日志保存在 `hmos/.build/v183-clipboard-fragment/`。Word、Excel 原生提供者和 ARM64 真机待验证。

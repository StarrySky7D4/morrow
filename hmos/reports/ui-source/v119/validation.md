# v119 / dev109 Codex 长消息

2026-12-03 · `0.1.0-hmos-dev.109` · `1000109` · `codex/ArkTsUI`

## 实现

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。展开输入框继续编辑当前会话草稿，完成后回到原输入框。宽屏展开时聚焦输入区，点按输入区可调出软键盘。历史中超过 1,800 个 UTF-16 单元的问题显示前 420 个 Unicode 标量，从入口打开可滚动且可选择的完整问题。[Flutter 长消息和对话列表](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_assist_card.dart)
- 消息列表按需渲染，打开会话或发出新问题时定位到最新位置。手动向上翻阅时保留位置，回到末尾后继续跟随回答。已完成的回答复用 Rust Markdown 预览，解析超出预览预算时保留完整纯文本。复制按钮使用回答原文和本机剪贴板。停止时保留已收到的文本以及停止状态。[ArkUI 列表](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-container-list/) · [鸿蒙剪贴板](https://developer.huawei.com/consumer/en/doc/harmonyos-references-V13/js-apis-pasteboard-V13/)
- 超过原 HTTP 请求预算的长问题继续通过 `morrow_read` 按需读取。问题和引用文本偏移按 Unicode 标量计算，并复用附件预览的标量计算逻辑。[Flutter 分段读取](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_reference.dart)

## 验证

- 5555 用 dev108 确认原输入框没有展开入口。dev109 展开编辑后返回，当前草稿与应用重启读回一致。
- 5557 使用最终隔离包确认宽屏展开时输入区有焦点、软键盘保持收起，完成后返回右栏。最终标准包在 5557 安装并打开总览和草稿弹层。
- 5555 在隔离包 `4214606df3a4a62b05dc71a0d456b242b9f89ab322daa0a85785265760e91407` 用本地 Chat Completions 端点生成 15,801 个 Unicode 标量的 Markdown 回答。复制回答后粘贴到展开的编辑器，重启和历史全文均读到同一段原文，SHA-256 为 `4410ae629436ae91e8538b0635ce60cb7b8f27b07e82488ed552b3cfa52c5ba2`。服务端核对偏移 0、2,400 和 14,400，对照跨页 emoji、分页长度和末页终止值。
- 同一隔离包在收到包含 emoji 的流式文本后点停止，服务端观察到连接在完整回答前关闭。重新启动后仍显示已收到的文本和已停止状态。测试路由和临时服务已关闭。
- 5555 使用最终隔离包，在翻阅旧消息时接收追加文字。两次复测中，旧问题在视窗内的坐标保持一致。受测试端点的 10 秒超时影响，回到末尾后的持续跟随仍待验证。
- ArkTS 界面与工具测试 1,504 项通过，覆盖问题折叠边界、跨 UTF-16 代理对的分页及历史摘要。
- 最终 API 26 标准调试包为 71,601,895 字节，SHA-256 为 `6fa56d304965f5f374288fa53f3bcdbcaef60ff78039a8b084337e90f3e1eab3`。最终隔离包 SHA-256 为 `8cad6903fa0346e2821f6984f0aeda238a0dd16ac9680a31b71f6e1b8405bc16`。两份包各核对 155 项构建输入，并复用 dev108 的 ARM64 和 x86_64 Rust 静态库。

保留键盘布局切换期间的首次窄屏粘贴失败，以及宽屏自动触发输入法权限对话框的日志。窄屏脚本等待实际焦点后继续，宽屏改为显式点按输入区时唤出软键盘。真机和真实模型服务仍待验证。

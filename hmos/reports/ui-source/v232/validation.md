# v232 / dev222 Markdown 图片逐处加载

`0.1.0-hmos-dev.222` · `1000222` · `codex/ArkTsUI`

## Flutter 对齐

- 对照 Windows Flutter 提交 `fb901c5beeb2024ca0d0773667f943fe42e7c386` 的 `lib/content/idea_markdown.dart`。同一网址出现在不同段落或表格单元格时，每个位置单独等待用户点选。点选后以 220 vp 显示图像，失败时按当前语言和替代文本提示。
- ArkUI 按单元格宽度让说明换行。图片按钮文案设为不可选，并由按钮接收点击，正文沿用原有的跨段选区。九种界面语言沿用 Flutter 图像文案。[ArkUI SelectionContainer](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-basic-components-selectioncontainer/)
- Markdown 和链接继续由现有 Rust 投影校验。随包复用 dev221 已校验的两套 Rust 静态库和对应动态库。

## 验证

- Markdown 和 Codex 共 77 项 ArkTS 测试通过，覆盖同链接的状态隔离及旧请求回调。
- 在 `5555` 和 `5557` 安装同源码隔离包。打开文档时本地 HTTP 服务收到零请求。只点选文中的第一个图片时，第二个位置和表格中的同链接还显示加载按钮。单独点选表格图片后，第二个位置仍等待操作。
- 两端通过同一份测试 PNG 的画面像素核对实际渲染。中心 RGB 为 `20,197,110`，图片显示区域分别为 660 px 和 633 px。HTTP 404 的提示指向所点选的替代文本，同 URL 的另一处仍可加载。重新投影后所有位置重新等待点选，文件路径引用显示为未导入。
- 保留窄屏初次标签越界及随后按钮点击未触发的采样和候选包。最终调整标签换行、文本选区与按钮点击后复测通过。回环服务和转发已关闭，两端均恢复常规 dev222 隔离包并打开工作台。ARM64 真机运行待验证。

## 产物

标准未签名双 ABI HAP 为 `morrow-hmos-dev222-dual-abi-unsigned.hap`，共 74,914,233 字节，SHA-256 为 `80ffccede528a137688615f40df02ddf2a8578449dd53c956e1e6c53b2107090`。构建输入、请求回执和屏幕采样保存在 `hmos/.build/v232-markdown-images`。

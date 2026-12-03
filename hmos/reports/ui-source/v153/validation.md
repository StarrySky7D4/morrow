# v153 / dev143 富文本剪贴板格式回退

2026-12-04 · `0.1.0-hmos-dev.143` · `1000143` · `codex/ArkTsUI`

## 实现

- Flutter 仅在成功得到表格内容时用表格 XML 替换已有的富文本结果。鸿蒙按每条剪贴板记录实际转换得到的内容选取正文，依次使用表格 XML、HTML、纯文本、RTF，再使用普通 URI 文本。标题等非正文字段优先使用纯文本。[Flutter 粘贴源码](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/clipboard_import.dart#L276-L338)
- 系统粘贴按钮授权后，原件沿用 Rust 附件导入。HTML 内嵌图片用已确认的附件 ID 写入 Markdown，剪贴板和编辑选区仍在原有事务边界内校验。[ArkUI 粘贴按钮](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/application-dev/reference/apis-arkui/arkui-ts/ts-security-components-pastebutton.md)

## 模拟器验证

- API 26 x86_64 宽屏 5557 在 v152 中复现。剪贴板同一条记录带有 HTML、纯文本和无法转换成工作表的 XML。HTML、XML、PNG 三个附件均保留，正文只插入了无格式文本。
- 窄屏 5555 和宽屏 5557 在 v153 使用同一份内容，从系统按钮粘贴到已保存的选区。前后文字保留，选区替换为 HTML 转换出的标题、粗体、斜体、表格和附有对应附件 ID 的图片链接。草稿中可见 HTML、XML 和 PNG 原件。
- 两台模拟器将草稿保存为卡片，杀进程重开后，从卡片详情读回标题及三个原件。截图确认窄屏正文显示富文本、表格与校验后的内嵌 PNG，宽屏也读回了同一内嵌图片引用并显示图片。
- 宽屏验证 XML 能转换时插入工作表中的 `Sheet outcome | 42`，并保留 HTML、XML、PNG 原件。窄屏验证 XML 与 RTF 同时提供且 XML 无法转换时，正文采用 RTF，两个原件随卡片保存。两种卡片重启后均可读回。

## 构建

- 1,564 项 ArkTS 模型及工具测试通过。新增两项集成测试覆盖 XML 被拒、转换结果为空、有效表格优先及 RTF 回退，核对 HTML、XML 和图片原件的字节摘要。
- 标准包和隔离包均核对 165 项源码与配置输入。标准包包含 ARM64 和 x86_64，所用 Rust 静态库与 v152 的哈希一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,747,645 | `c791fe1e0d6c83aaa7135a384555e119d3dd399925df38e48021046279446da3` |
| x86_64 隔离测试 HAP | 43,512,796 | `2791d0d2d55d8f2b352045b7a74f272ca7b4d3be44d02286b9fa8014046c71d9` |

实际第三方 Office 提供者、ARM64 真机和正式签名待验证。

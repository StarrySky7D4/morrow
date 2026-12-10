# v214 / dev204 工作簿附件阅读

2026-12-11 · `0.1.0-hmos-dev.204` · `1000204` · `codex/ArkTsUI`

## Flutter 对照

Windows test.58 的附件卡片提供打开和另存，普通文件交给系统关联应用。鸿蒙沿用附件卡片和本地预览弹窗，将 `.xlsx` 接入应用内只读阅读器，同时保留默认应用打开和系统原件预览入口。dev203 在两台模拟器上打开样本时均报告缺少对应应用。华为也将 `.xlsx` 列为模拟器 Preview Kit 不支持的格式。 [Flutter 附件卡片](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/attachment_view.dart#L84-L110) · [Flutter 文件打开](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/file_access_native.dart#L33-L62) · [华为 Preview Kit](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/preview-introduction/)

## 工作表与 Rust 复用

- 沿用附件副本的长度与 SHA-256 校验、Office ZIP/XML 读取及 DOCX 的包内关系解析。工作表按工作簿的可见顺序显示，优先打开可见的活动工作表。已有卡片和草稿继续沿用原附件记录。 [SpreadsheetML 工作表关系](https://learn.microsoft.com/en-us/office/open-xml/spreadsheet/how-to-get-worksheet-information-from-a-package)
- 网格每次读取 24 行、6 列，保留空隙、合并范围与其源单元格。支持按行列翻页、输入地址跳转、切换工作表及复制单元格或当前区域。区域复制用制表符分隔，保留嵌入的引号、制表符和换行。
- 支持共享及内联文字、布尔值、错误、公式缓存和常用日期、时间、百分比与小数格式。选中公式单元格时显示其计算式，缺少缓存时显示相应状态。当前范围为只读工作表数据，复杂样式、图表和公式重算需要完整 Office 应用。 [共享字符串](https://learn.microsoft.com/en-us/office/open-xml/spreadsheet/working-with-the-shared-string-table) · [SpreadsheetML 单元格](https://learn.microsoft.com/en-us/dotnet/api/documentformat.openxml.spreadsheet.cell) · [数值格式](https://learn.microsoft.com/en-us/dotnet/api/documentformat.openxml.spreadsheet.numberingformat)

## 模拟器验证

使用 1320 × 2232 的 5555 与 3184 × 2232 的 5557。先在 dev203 保存合成工作簿，升级安装最终 x86_64 隔离包后重启，按同一卡片和附件 ID 打开。两个尺寸均核对三列合并标题、页内滚动、行列翻页、可见工作表、共享文字、百分比和日期。草稿入口均从系统文件选择器重新导入样本后打开。

首次实测发现点击后地址栏已更新，公式与复制状态未跟随。改为直接绑定选中单元格后复测。两端均核对 `B4` 的公式 `=SUM(B2,0.5)` 与缓存 `1251`，以及 `A5` 缺少缓存时的状态。以真实剪贴板在工作台搜索框回读多行单元格和带制表符的区域文本。

窄屏额外验证水平滑到 F 列、直接跳转 `Z60`，以及从 `AA62` 读到跨区合并的源单元格 `Z61`。宽屏按行列翻到 `Y49–AA62` 后核对了远处的单元格和合并区域。宽屏键入地址的测试遇到系统输入法授权弹窗，选择取消授权，键入路径待复测。窄屏从预览调用默认应用后返回原卡片，系统仍报告缺少关联应用。用旧卡片复测了 DOCX 正文和 PDF 预览。

用系统保存选择器将两份样本各另存到一个不同于导入文件的路径。回传逐字节比较，并在模拟器端核对 SHA-256。

| 模拟器 | 字节 | 另存 SHA-256 |
| --- | ---: | --- |
| 5555 | 6,405 | `83d9f876a40d956a5e58a687b5c38831259dcc7e6a3d9d701dbca764971f4de8` |
| 5557 | 6,412 | `25ae7b8ab6bb00435cb6dbd6c85d5fdf6b4d85f469d23bdb0b736db2a46e3479` |

## 构建与自动测试

- Rust 291 项通过，23 项保持默认忽略。覆盖自定义包内路径、活动工作表、隐藏工作表、稀疏坐标、合并范围、摘要校验与 1900/1904 日期制式。ArkTS 与工具 1,666 项通过。
- 标准包核对 `dev.morrow.hmos`、版本 `1000204`、两种 ABI 和 HAP 内容校验。181 项应用输入与 413 项原生输入同构建源一致。真机运行和正式签名仍待验证。

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准双 ABI | 74,478,797 | `65ad7e008de1df800edf38a5df67d48c3127da124a0c9d4579c4520f4b04cbc4` |
| x86_64 隔离包 | 44,916,439 | `e70999c2d333bb30e5f6c6e8e3f1d409e82a8d585ebd4546057b03f182ef9d2c` |

样本、布局回执、截图、首次失败日志、构建输入和原件回传位于本机 `hmos/.build/v214-workbook-reader`。

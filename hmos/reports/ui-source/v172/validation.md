# v172 / dev162 剪贴板文件原件与批量导入

2026-12-04 · `0.1.0-hmos-dev.162` · `1000162` · `codex/ArkTsUI`

## 实现

- 按 Flutter 的文件 URI 读取流程处理每条复制记录，按原顺序保留独立附件及文件名。两份字节相同的显式复制文件可以各自在草稿和卡片中引用。只有文件图片的正文粘贴仍在原文末尾追加已确认的附件引用。[Flutter 剪贴板文件读取](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/clipboard_import.dart#L126-L165) · [Flutter 图片引用](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6205-L6228)
- 准备阶段遇到不可读取的文件会提示错误，仍可读取其他记录。剪贴板快照、编辑目标或草稿发生变化时终止旧操作。文件继续由系统粘贴按钮授权，通过现有 Rust 文件流校验并按原草稿回执提交。工具栏显示当前粘贴目标。[Flutter 单项读取错误](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/clipboard_import.dart#L269-L276) · [鸿蒙粘贴授权](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/pastebutton/)

## 模拟器对照

API 26 x86_64 两台模拟器从独立样本应用通过系统剪贴板复制文件，在 Morrow 编辑器点按系统粘贴按钮。两份 PNG 源文件 SHA-256 均为 `05b74bd36a18b2e27086a4b531306622706b7f9cc650375dcf2567f490c347a2`。

| 场景 | v171 | v172 |
| --- | --- | --- |
| 窄屏 5555 复制两份字节相同、文件名不同的 PNG | 只导入第一份 | 两个原件按顺序进入草稿，原正文保留并生成两个独立图片引用。保存及重启后可以按各自文件名打开，均成功解码。 |
| 宽屏 5557 复制两份有效图片、中间一个缺失文件及一条文字 | 读取缺失文件时报错，未导入图片或插入文字 | 显示单项读取失败及附件 2/2。文字进入正文，两个原文件在保存及重启后仍以原顺序显示。 |

初次在窄屏安装新版时设备报告存储不足。为本轮测试构建的剪贴板样本应用移除未使用的原生库后，安装体积从约 34.65 MB 降到 1.92 MB，窄屏可用空间从约 620 MiB 升到约 682 MiB，两个模拟器随后均完成升级。宽屏复测通过 Tab 选择粘贴目标。原始布局树、安装回执和测试日志保存在 `hmos/.build/v172-clipboard-files/`。[鸿蒙安装错误 9568288](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/bm-tool/)

## 构建

ArkTS 模型与工具测试 1,608 项通过。回归覆盖同摘要的不同附件名、部分文件读取失败和文件读取期间剪贴板变更。两类调试包各核对 167 项构建输入，ARM64 与 x86_64 Rust 静态库均复用 v171 对应产物。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 73,174,418 | `50ec728c3551896ce116760d71ef835e59d41743f5a5aae95034971b71d043b7` |
| x86_64 隔离测试 HAP | 43,843,966 | `eb39cdba6564fa42ea40f6b78fa4cbce3139f027244473f928b947380bcd22d0` |

ARM64 真机、其他剪贴板来源及正式签名待验证。

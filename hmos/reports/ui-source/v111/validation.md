# v111 / dev101 附件的默认应用打开

2026-12-03 · `0.1.0-hmos-dev.101` · `1000101` · `codex/ArkTsUI`

## 实现

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。普通附件点按时请求系统打开，现有的可预览媒体进入预览弹层。普通附件行另有系统预览和另存按钮。Windows 限制直接打开的可执行文件、脚本和快捷方式进入另存流程。[Flutter 附件行](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/attachment_view.dart) · [Windows 文件打开](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/attachments/file_access_native.dart)
- 复用 Rust 的按卡片修订或草稿快照读取。核对长度与已有 SHA-256 后，仅向系统申请授予已校验副本的读取权限。由系统按文件匹配应用。返回后保留副本，用户结束查看后清理。系统明确返回无匹配应用时回收未使用的副本，可继续预览或另存。[鸿蒙文件打开接口](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/file-processing-apps-startup/)

## 验证

- ArkTS 界面与工具测试 1481 项通过，其中附件打开模型 22 项覆盖只读请求、无匹配应用、打开结果未确认、受限后缀和清理。Rust 附件集成测试 7 项通过。ARM64 和 x86_64 的 Rust 静态库逐字节复用 dev.100。
- API 26 未签名标准调试包为 49,647,457 字节，SHA-256 `3ab3e14da574ce45c1b2d72c84f07d0d74bdf0be631e7b3b955a3dc7b7c5a41b`。隔离包为 49,647,535 字节，SHA-256 `fbb712d64b3f6eed6c7463d94f936672b0f1e1a6d50c2937a6c278e561540e3a`。
- Pura X View2 中，普通文本附件从编辑器打开，再从进程重启后的卡片详情打开。系统阅读器显示了相同文件名和完整的 56 字节测试内容。关闭阅读器并确认清理后，原附件仍可打开。
- 另从附件行的眼形按钮实测 PreviewKit，系统显示相同的文本。返回详情后通过「关闭系统预览」和「已结束查看，清理临时文件」完成清理，附件再次可打开。
- 首次脚本等待独立接收器时，系统实际打开了内置阅读器。阅读器里的「使用其他应用打开」显示暂无可用打开方式。第三方应用的写入拒绝仍待设备验证，模型已核对请求只包含读取授权。
- 两台模拟器均安装上述标准包，并打开工作台、草稿和服务运行页。已移除暂放在 Pura X View2 文档目录的测试文件和独立接收器。

Office、PDF 等其他文件类型的默认应用交接，以及 ARM64 真机运行待验证。

# v118 / dev108 Codex 会话管理

2026-12-03 · `0.1.0-hmos-dev.108` · `1000108` · `codex/ArkTsUI`

## 实现

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。会话选择器旁新增管理菜单。归档会话从选择器移出，可在归档窗口恢复并打开。删除对话框显示会话名。当前会话归档或删除后打开首个活动会话，必要时新建空会话。[Flutter 会话控件](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_session_controls.dart) · [Flutter 会话状态](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_sessions.dart)
- 每个会话保存自己的未发送文本和操作选项。停止编辑约 350 毫秒后保存，切换、归档和发送前立即提交当前输入。发送获准并写入会话后清空已提交的草稿。旧记录可直接打开，归档后的回答和引用仍随会话保存。
- 继续使用现有会话文件。每次更新将完整记录写入临时文件再替换。写前检查已读取的记录，防止旧面板覆盖新版本。宽屏右栏与窄屏弹层复用会话菜单和对话框。[ArkUI 菜单](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-universal-attributes-menu/) · [ArkUI 自定义对话框](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/arkts-common-components-custom-dialog/)

## 验证

- 5555 先用 dev107 确认会话选择器旁只有新建入口。升级后验证两份新建测试会话的名称、草稿和操作选项独立恢复。归档后重新启动，归档会话从活动选择器移出，恢复后重新显示原草稿和选项。
- 对归档会话和活动会话分别取消删除，再确认删除。取消时会话仍在对应列表中。确认后重新启动，两个测试会话均已从对应列表移除。
- 5555 使用隔离的本地 Chat Completions 流验证发送。取消确认后保留原草稿，服务端收到零次请求。明确确认后收到一次请求，草稿清空。重新启动后回答仍在，草稿保持清空。已关闭临时服务和转发。
- 5557 验证宽屏右栏的菜单和归档窗口，复查拖入两张卡片、工作台顺序、引用读回和右栏选择的重启恢复。最终标准包在 5557 安装并打开总览和草稿弹层。
- ArkTS 界面与工具测试 1,502 项通过。覆盖旧版记录、归档恢复、最后一个活动会话、在途会话拒绝、旧面板冲突和文件替换失败。
- API 26 标准调试包为 71,502,111 字节，SHA-256 为 `6d3668d4ac4b835efc984725c5af2d47be9a480586abe7b7cf249dec603f47e9`。最终隔离包 SHA-256 为 `1cb8b3fcc44a87b6f80681de54936cf64709f5f957abe393a551a63ba78be462`。两份包各核对 152 项构建输入，ARM64、x86_64 宿主 Rust 库复用 dev107。
- 保留首次 ArkTS 构建失败日志。改用已声明字段构造会话状态并为弹层状态提供初始值后，在独立目录重新构建。发送复测改用设备已存的 Chat Completions 路径，并从确认弹层内定位确认按钮。

真机和真实模型服务仍待验证。

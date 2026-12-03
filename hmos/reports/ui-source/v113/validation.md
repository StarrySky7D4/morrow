# v113 / dev103 Codex 卡片助手

2026-12-03 · `0.1.0-hmos-dev.103` · `1000103` · `codex/ArkTsUI`

## 实现

- 对照 Windows test.58 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。工作台可打开右侧助手，窄屏从同一入口打开弹层。会话可新建、切换，正文引用按卡片 ID 和修订保留。发送确认列出模型、目的地址和本轮卡片。[Flutter 工作台助手](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/pages/codex_cards.dart) · [Flutter 会话请求](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_conversation_run.dart)
- 原版 Rust `codex_assist` v0.4.0 作为内置 Wasm 插件，处理会话输入和草稿建议。用户启用后，运行请求绑定内置包摘要。联网使用「网络与文件访问」中已启用的 HTTP forward 插件及获批 POST 端点。保存端点引用、模型和路径，凭据继续由原有密钥库提供。[原版 Rust 插件](https://github.com/StarrySky7D4/morrow/tree/fb901c5beeb2024ca0d0773667f943fe42e7c386/plugins/codex_assist)
- 支持 Responses 与 Chat Completions 流。一次发送允许模型按页读取已确认卡片及会话记录。发送结果不明时按原请求身份核对，确认终止后读取结果。完整回答可作为新草稿，单卡改写可在原修订和草稿状态确认后进入编辑器。

## 验证

- ArkTS 测试 1490 项通过。新增 5 项覆盖完整流终止、重复或未授权工具调用、Chat Completions 工具结果、引用修订及同一请求核对。
- 内置 Wasm SHA-256 `974697d921b204337244912f13eab8a1dc3035e2446225ea98f3dd3cc2abbbee`，插件归档 SHA-256 `04d38e1bef944e6b23e90d1f205675a2cafc8130c7bb1160e14c1191c3f7c750`。`hmos/scripts/build-codex-assist.ps1` 可重建归档。
- API 26 标准调试包 50,024,772 字节，SHA-256 `4f0ef92cf6ff8d61c7b2e86dc9fd2c500b08c57d8fba24054f02ef971c075617`。隔离包 50,024,838 字节，SHA-256 `096507c8bdd0acc42b3583ed0c593310a6c5c0c639a02872cfad65e979461925`。两份包各核对 147 个构建输入，ARM64 与 x86_64 宿主 Rust 库逐字节复用 dev.102，助手 Wasm 独立构建。
- 首轮隔离包 `46d40bc8…` 的两轮响应均已完成。重启可读回回答，但发送后的列表没有即时更新。调整为直接读取当前会话状态后重新构建两份调试包。
- Pura X View2 使用最终隔离包完成本地 Responses 流程。取消发送时端点未收到请求。确认后端点收到两轮请求，第一轮收到引用，第二轮读到该卡片的原正文。回答在当前会话显示，重启后仍可查看。将回答带入新草稿，显式保存并再次重启后读到新卡片的正文，查看及保存均未触发额外请求。
- 两台模拟器均安装最终标准包并打开工作台、草稿和服务运行页。TripleFold 核对右侧助手不遮挡工作台，关闭后恢复外观栏。已关闭测试端点并移除临时转发及文件。

桌面 Codex 登录、附件读取与会话归档待接入。Chat Completions 已通过解析测试，设备协议流程、真实模型服务及 ARM64 真机待验证。

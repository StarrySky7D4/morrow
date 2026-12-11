# v235 / dev225 Codex 引用卡片

`0.1.0-hmos-dev.225` · `1000225` · `codex/ArkTsUI`

## Flutter 对齐

- 对照 Windows Flutter 从引用标签打开卡片的操作。鸿蒙窄屏将会话保留在卡片详情下层，关闭详情或完成编辑后返回同一会话。显式关闭会话和离开工作区继续结束当前连接的使用范围。[Flutter 引用标签](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_assist_card.dart#L848-L876)
- 发送确认前经原 Rust 工作台接口按顺序读取所选卡片，显示最新标题及更新标记。确认后再核对相同修订，写入当轮引用和会话状态。确认后出现新修订时保留问题并要求重新确认。模型按需读取仍使用本轮修订和附件校验。[Flutter 卡片选取与版本检查](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_reference.dart#L41-L56)

## 验证

- 窄屏 dev224 复现关闭引用详情后回到工作台，再打开 Codex 才读回原草稿。dev225 初版验证直接返回同一会话。首次复测发现取消确认后发送按钮未恢复，改为由同一响应式状态控制准备和确认阶段。初版包、原截图和回执留存。
- 53 项 Codex 定向回归通过，覆盖读取最新标题、引用顺序、旧会话历史保留、取消后的可用状态、过期选择和确认后版本变化。
- 最终包在窄屏 `5555` 和宽屏 `5557` 验证关闭引用详情后返回原会话。窄屏把已引用的测试卡片改名，原会话保留未发送问题。发送确认列出新标题及更新标记。第一次取消产生零次请求，第二次确认后回环端点收到三轮请求。
- 窄屏在请求执行中打开并关闭引用详情，随后收到完整回答。通过 `morrow_read` 读回改名后的卡片和原文本附件。接收附件的 SHA-256 为 `c2c1f780551791a70f6b3d81afb397d8544281f0c67bface0ba084b81c499cc4`。
- 冷启动读回新版本引用与已保存回答，回环端点的请求计数保持三次。测试服务和转发均已关闭。回环使用受控 Responses 事件，真实生成模型及 ARM64 真机待验证。

## 产物

标准未签名双 ABI HAP 为 `morrow-hmos-dev225-dual-abi-unsigned.hap`，共 74,938,408 字节，SHA-256 为 `8ba5c44d1a0928ca2b3a1a607e07f4d71afd764e40198b47c64853c66959828c`。两种架构沿用 dev224 打包的 Rust 和 NDK 库。构建输入、窗口回执和测试服务日志保存在 `hmos/.build/v235-codex-reference-review`。

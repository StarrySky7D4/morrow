# v237 / dev227 宽屏 Codex 输入与焦点

`0.1.0-hmos-dev.227` · `1000227` · `codex/ArkTsUI`

## Flutter 对齐

- 宽屏 Codex 默认使用键鼠。模型连接、自定义模型、重命名、引用搜索和长文草稿获得焦点时，保留当前输入界面。用户可从 Codex 侧栏启用系统软键盘。窄屏按系统软键盘交互。[Flutter 模型连接](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_connection_dialog.dart#L236-L298) · [Flutter 模型选择](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/codex_model_picker.dart#L127-L139) · [华为软键盘管理](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-manage-keyboard/)
- 完成长文草稿后，发送按钮立即按草稿和连接状态更新。宽屏关闭侧栏前，焦点回到工作台的 Codex 按钮，当前资料库继续持有已确认的请求。

## 验证

- 首版候选的焦点属性仍允许点按唤起系统键盘。后续候选用空自定义键盘验证宽屏模型连接可键入并保存，随后复现长文关闭时发送状态未刷新，以及宽屏收起侧栏时系统键盘抢占前台。各轮回执和构建包留存。
- 55 项 Codex 定向测试通过。标准双 ABI HAP 和 x86_64 隔离 HAP 的构建输入、包内 ABI、复用 Rust 与 NDK 库、产物大小及 SHA-256 均核对。
- 宽屏 `5557` 验证模型连接可键入并保存。交付包复测会话重命名、自定义模型、引用搜索和长文草稿。长文点「完成」后立即可发送。收起侧栏时，窗口检查确认工作台 Codex 按钮获得焦点。
- 宽屏和窄屏 `5555` 分别等待首轮回环请求后关闭面板，服务端在面板关闭后放行读取请求。两台模拟器各完成一次卡片读取及两轮 POST，面板重开和冷启动均读到同一回复，请求次数保持两次。
- 窄屏点按连接表单唤起软键盘。宽屏显式启用软键盘触发系统输入法授权页，测试使用「取消」结束授权交互。
- 真机、实际外接键盘及真实生成服务待验证。测试服务仅监听本机回环地址。

## 产物

标准未签名双 ABI HAP 为 `morrow-hmos-dev227-dual-abi-unsigned.hap`，共 74,963,663 字节，SHA-256 为 `50262c83214cf997125910d527ca47ce6c5821431dd11b60ec3a4abf6b80e144`。最终构建输入、设备回执及回环日志在 `hmos/.build/v237-codex-focus-return`。本轮分阶段压缩了 16 个本地构建中间文件或缓存副本，各文件压缩前后的长度与 SHA-256 一致。

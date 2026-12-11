# v239 / dev229 工作台键鼠输入

`0.1.0-hmos-dev.229` · `1000229` · `codex/ArkTsUI`

## Flutter 对齐

- 对照 Windows Flutter `test.58` 的搜索焦点与快捷记录回车提交。在宽屏模拟器上运行 `dev228`，鼠标点击工作台搜索框时出现小艺输入法授权页，工作台离开前台。[Flutter 搜索](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L2355-L2394) · [Flutter 快捷记录](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L2945-L3010)
- `dev229` 在视口宽度达到 1050 vp 时默认使用硬件键盘。搜索和快捷记录复用 Codex 的空自定义键盘组件。搜索框旁的键盘按钮可以在本次运行中启用系统软键盘，窄屏点按输入框仍会唤起软键盘。[Codex 键鼠输入](../v237/validation.md)

## 验证

- 72 项定向测试通过，覆盖工作台滚动、卡片查询、Codex 与文件任务。标准 HAP 核对了复用的 Rust 和 NDK 库，以及包内的 `arm64-v8a` 和 `x86_64` 负载。
- 两台模拟器均安装并确认版本号 `1000229` 的隔离 x86_64 HAP。宽屏 `5557` 的鼠标点击和 `Ctrl+K` 均可聚焦搜索框并输入，系统输入法授权页未出现。滚到快捷记录后鼠标点击并输入，底部页脚仍可见。按回车保存测试卡片，搜索和冷启动读回均找到标题 `Capture229_5557_757974` 与卡片 `15c3f867-ed8d-4f0a-a2b3-adc23c64b86e`。
- 窄屏 `5555` 的搜索与快捷记录分别点按后出现系统软键盘。宽屏显式启用软键盘后，点按搜索出现小艺输入法授权页。模拟输入点击「取消」和按返回键后仍见该页，重启隔离应用后回到工作台。既有 Codex 连接页的软键盘路径也复现了点击「取消」后授权页仍在的现象。系统软键盘授权后的宽屏输入、实际外接键盘和 ARM64 真机安装待验证。

## 产物

标准未签名双 ABI HAP 为 `morrow-hmos-dev229-dual-abi-unsigned.hap`，共 74,996,021 字节，SHA-256 为 `a6119d699122fa17099bbb72db82f99bf05d1fae53878648ee9956793cc129d1`。构建输入、两份 HAP 的校验结果及模拟器回执保存在 `hmos/.build/v239-workbench-input-focus`。本地构建期间对 17 个已核实的缓存文件进行无损压缩，文件长度和 SHA-256 前后一致。

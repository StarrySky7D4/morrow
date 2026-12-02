# v97 受保护的 API 请求头凭据

2026-12-03 的调试版为 `0.1.0-hmos-dev.87` / `1000087`。对照 Windows test.58 的凭据界面和 Rust 宿主 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。在「网络与文件访问」可创建、替换、停用 API 凭据，查看编号与有效期。端点编辑器可选择凭据，绑定后可以继续使用原版 Windows 转发插件。 [Flutter 凭据界面](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/credential_manager.dart) · [Windows 凭据宿主](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/workbench_host/src/credential_control.rs)

## Rust 与鸿蒙密钥库

- 继续使用原工作台数据库的权限记录、修订号和快照。鸿蒙凭据使用应用 HUKS 密钥进行 AES-256-GCM 加密，带随机 nonce，并认证内容库身份、凭据编号、修订号和有效期。共享 Rust 记录只增加鸿蒙凭据提供方，继续识别 Windows DPAPI 记录。 [鸿蒙 HUKS NDK](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/huks-encryption-decryption-ndk/) · [OpenHarmony AES-GCM 参考](https://github.com/openharmony/docs/blob/master/en/application-dev/security/UniversalKeystoreKit/huks-encryption-decryption-ndk.md#aesgcmnopadding)
- 输入框遮蔽秘密内容，成功或失败后清空。持久化记录的请求头与值均加密，凭据列表只返回元数据。插件 I/O 帧携带引用。网络层在同一任务的端点和凭据授权均有效时解密并注入请求头，拒绝同名的普通请求头。
- 批准绑定需同时获得插件的 HTTP 和凭据权限，端点有效期不能超过凭据有效期。在途任务绑定端点与凭据的修订，停用或轮换时使原授权失效。

## 模拟器验证

- 两台 API 26 x86_64 模拟器使用原版 Windows HTTP 转发插件和独立验证包，预填测试信任根和合成凭据。通过界面确认保存、批准插件权限、绑定端点并提交本机 HTTPS 请求。两台分别重启后读取原凭据，轮换后再重启，通过原端点使用新凭据。服务端根据收到的请求头确认使用的版本。
- 在窄屏测试库中直接读取同一凭据的第 1、2 版记录，核对 HUKS 标记、不同 nonce 与加密载荷，解包后的记录中未找到测试请求头名称或秘密内容。读回宽屏第 2 版的加密记录。核对使用了限定到验证包及单个凭据编号的只读查询。
- 窄屏停用凭据时已有一笔 HTTPS 请求在途。服务端观测到该连接提前关闭，数据库读回第 3 版停用记录。此前请求的远端效果仍未知。
- 窄屏首次端点保存后，驱动因目标地址滚出可视区未能确认结果。测试库已存在该批准。恢复后读取并使用同一条目，未创建重复批准。
- 两台重启后均确认停用状态，凭据绑定的端点不再出现在任务选项中，服务端未收到后续请求。停用测试端点并撤销插件测试权限后，两台安装最终产品调试包并打开概览、草稿与 API 凭据面板。公网 HTTPS、OAuth 和 ARM64 真机运行仍待验证或实现。

## 构建与回归

- 243 项 Rust 主机回归通过，20 项跳过。新增请求头校验、库身份与修订绑定、同名普通请求头拦截。ArkUI 与工具回归 1,478 项通过。
- ARM64 与 x86_64 原生库、API 26 调试包构建通过。产品包 `dev87-http-credentials.hap` 为 44,749,285 字节，SHA-256 `14722A60A38DE636B437F06DA202D2F0EB3337C8B87D3DDC2BF690261C924B6D`。产品与验证包的双架构原生库排除 ELF 构建标识后逐字节一致，并链接 HUKS NDK。产品包未包含测试端点或测试值。
- 日志、调试包及设备快照保存在本地 `hmos/.build/v97-http-credentials/`。

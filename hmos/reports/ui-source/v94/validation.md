# v94 网络与文件访问和端点批准

2026-12-03 的调试版为 `0.1.0-hmos-dev.84` / `1000084`。参照 Windows test.58 发布源码 `fb901c5beeb2024ca0d0773667f943fe42e7c386`，设置新增「网络与文件访问」。可逐项保存和撤销插件声明的权限，为获批的插件包创建、替换和停用 API 端点批准。额度字段窄屏单列、宽屏双列。 [Flutter 设置页](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/io_settings_page.dart) · [Flutter 端点编辑器](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/endpoint_manager.dart)

## Rust 复用

- 导入含 I/O 声明的包时检查包摘要、声明和 Wasm 模块。权限复用 Rust 注册表的版本与子集校验。保存端点时再校验当前包和 HTTP 权限。
- 端点政策包含公网 HTTPS、本机 HTTP、本机 HTTPS、允许的方法、期限、额度和可选 DER 信任根。源地址按 Windows 的配置规则校验。保存复用原工作台的端点记录和事务，立即读回核对。列表分页绑定同一个快照，替换和停用核对原条目版本。 [Windows 端点后端](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/workbench_host/src/endpoint_control.rs)
- 审批流程只写入策略记录。HTTP 请求执行、凭据管理和其他 I/O 宿主接入仍待迁移。

## 模拟器验证

- Pura X View2 与 TripleFold 均从系统选择器导入由 test.58 原始 HTTP-forward 源码构建、按 Windows 包配置生成的验证插件。Wasm SHA-256 为 `B1BD7435F6D67D817462EC43CA0A728B0DCDC0C5BAE7221CA55C87FD0FC2477E`，插件包 SHA-256 为 `91BB36D60896870932787B6F00EF05B90C5920317F3CB105BD91D241847B7139`。 [Windows 插件源码](https://github.com/StarrySky7D4/morrow/tree/fb901c5beeb2024ca0d0773667f943fe42e7c386/plugins/http_forward)
- 两台均验证批准 HTTP 权限后可直接打开端点表单，创建 HTTPS 端点，将方法从 GET 替换为 GET 和 POST，撤销插件权限后停用原端点，重启读回停用条目。窄屏直接输入地址。宽屏系统输入法弹出授权提示，独立验证包预填地址。宽屏用系统选择器选择 DER 信任根，并在重启后的替换表单中读回证书状态。
- 首轮设备验证发现端点按钮沿用加载时的禁用状态。绕开父级加载状态的复验仍重现，改为让按钮订阅页面状态后，两台均通过。宽屏预填夹具的第一份包名配置有误，核对包名并重新构建后完成以上验证。
- 最终产品调试包 `dev.morrow.hmos` 已在两台 API 26 x86_64 模拟器安装，验证概览、草稿和网络与文件访问入口。验证包和产品包两种架构的 `libmorrow.so` 排除 ELF 构建标识后逐字节一致。ARM64 真机运行与正式签名待验证。

## 构建与回归

- 238 项 Rust 主机回归通过，20 项跳过。新增覆盖权限不足、失效的注册表版本、三个源地址配置、非法证书与额度、并发记录变动导致的分页失效、升级后重新绑定包摘要、停用和重启读回。
- ArkUI 与工具回归 1,478 项通过。首轮失败来自旧外观测试对路由条件的固定匹配，随新增路由更新该断言并重跑。Rust 首轮检查发现分页参数类型不符，修正后完成构建。一次产品打包因 Windows 构建日志被占用失败，隔离构建目录后成功。日志和截图保存在本地 `hmos/.build/v94-endpoint-approvals/`。
- ARM64、x86_64 原生库与 API 26 HAP 构建通过。未签名调试包 `dev84-endpoint-approvals.hap` 为 38,905,107 字节，SHA-256 `D49E83AA5419E36C51405CA4471E42BAD05BBD0DCD05402DAF12BD17D0F43705`。共享 Rust 源码与 dev.83 一致。

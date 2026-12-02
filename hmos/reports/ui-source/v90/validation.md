# v90 插件版本与依赖调用

2026-12-02 的调试版为 `0.1.0-hmos-dev.80` / `1000080`。依赖声明沿用 Flutter 插件详情的信息顺序。HMOS 在声明下方提供版本选择、绑定状态和解除绑定入口。候选版本由 Rust 根据版本约束、处理器和输入输出类型筛选。 [Flutter 插件库](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/plugin_library.dart)

## Rust 复用

- 沿用共享 Rust 包目录、注册表和依赖请求协议。绑定记录调用方和依赖插件各自的包摘要。重启恢复绑定，停用必需的依赖会暂停执行，替换任一绑定版本后需要重新确认。
- Wasmi 为每个调用运行对应包的已声明处理器。单次任务最多沿依赖链调用四层，每次插件执行最多发起八次调用，整个任务最多十六次。重复请求和活动路径中的循环会终止该次转换。修改关联绑定会关闭正在运行的表单。 [Windows 依赖执行](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/plugin_runtime/src/dynamic_dependencies.rs)
- 本次执行范围为已绑定的纯转换。工作台对象授权、依赖结果驱动的编辑事务和 HTTP 等平台服务仍待对齐。

## 构建与回归

- Rust 回归 234 项通过，20 项跳过。Windows SDK 原版 Rust、C 和 C++ 调用方均通过配套原版依赖包返回预期字节。测试同时核对重启恢复、停用、解绑、换版、嵌套调用、循环以及关联表单撤销。四个包的 SHA-256 与上游清单相符。 [Windows SDK 二进制清单](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/sdk/compat/guest-v1-rc1/SHA256SUMS)
- 首次 Rust 回归因原版包声明的工作台权限和初选依赖包的处理器不匹配失败三项，退出码为 `101`。按 Windows 的纯转换执行规则处理权限声明并更换为配套原版依赖包后，完整重跑通过。首次日志和复验日志均保存在本地 `hmos/.build/v90-plugin-dependencies/`。
- ArkUI 与工具回归 1,472 项通过。ARM64、x86_64 原生库和 API 26 HAP 构建通过。未签名调试包 `dev80-plugin-dependencies.hap` 为 38,182,658 字节，SHA-256 `A39B28F5955AA9E0BB0510AE6E67EAD3F6B2C22783FBEB16E374B6A01B717DFD`。

## 模拟器验证

- 在 Pura X View2 和 TripleFold 的独立验证应用 `dev.morrow.hmos.dependencyfixture` 中，从系统选择器导入原版调用方和依赖包。两台均确认未绑定或依赖停用时转换入口隐藏，选择版本并启用依赖后恢复入口。停用和解除绑定均能撤回入口。
- TripleFold 从文件读取 `abc` 并输出 `A[B:CBA]`，重启后再次运行得到相同结果。Pura X View2 重启后保留绑定，输入文本 `abc` 得到相同结果。Pura X View2 的测试文件选择器退出后未交付输入文件，文件输入在该设备上的复验仍待完成。
- 产品包 `dev.morrow.hmos` 已在两台 API 26 x86_64 模拟器上安装，并打开概览和草稿列表。两种窗口尺寸的插件绑定和转换界面均已查看截图。ARM64 实机运行与正式签名仍待验证。

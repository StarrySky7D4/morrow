# v91 插件工作台权限

2026-12-02 的调试版为 `0.1.0-hmos-dev.81` / `1000081`。「插件管理」在导入预览展示插件声明的权限。安装后可以逐项选择并批准启用。运行中的插件可保存修改后的批准范围，停用保留已保存的选择。 [Flutter 权限界面](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/plugin_library.dart)

## Rust 执行规则

- 复用共享注册表的版本校验、权限子集合校验和持久化。保存决定时核对包摘要和注册表修订。启用使用 Windows 的先保存批准范围、再启用顺序。如果批准范围已落盘而启用失败，界面按读回状态显示已保存的批准。升级时只保留新版仍声明的已批准项。 [Windows 注册表调用](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/workbench_host/src/plugin_catalog.rs)
- 纯转换、依赖节点和每次表单回执均用相应版本的批准范围创建 Rust 工作台连接，结束后关闭连接。纯转换允许使用传入数据和已绑定的转换依赖。具体卡片对象的授权、依赖结果驱动的编辑事务和平台服务任务仍待接入。
- 共享来源复核共覆盖 228 项。227 项与冻结清单一致，`core/src/store/card_snapshot.rs` 的差异已存在于 dev.80，当前内容与 dev.80 提交一致。

## 构建与回归

- 235 项 Rust 主机回归通过，20 项跳过。新增用例核对超出声明、重复和未知权限的拒绝、过期决定、停用与重启后保留批准、换版重审以及修改批准后撤销已打开的表单。
- ArkUI 与工具回归 1,472 项通过。首轮 HAP 编译因权限组件属性与 ArkUI 内置属性重名失败，退出码为 `1`。更正属性名后完成构建并重跑界面与工具回归。
- ARM64、x86_64 原生库和 API 26 HAP 构建通过。未签名调试包 `dev81-plugin-approvals.hap` 为 38,234,263 字节，SHA-256 `A081976001393526D01DA23513DC807A31C77749FF5771214C4AAABF630A5526`。日志和模拟器证据保存在本地 `hmos/.build/v91-plugin-approvals/`。

## 模拟器验证

- Pura X View2 和 TripleFold 使用独立验证包 `dev.morrow.hmos.approvalfixture` 导入 Windows SDK 原版调用方和依赖包。两台均看到读取与编辑权限初始未勾选，批准读取后启用，重启读回相同选择。随后取消读取并批准编辑，停用、重启再启用后仍只保留编辑权限。
- Pura X View2 的文本输入和 TripleFold 的文件输入均将 `abc` 转为 `A[B:CBA]`。窄屏文件输入仍待复验。用 dev.80 复查时观察到文件选择器在进入 Download 后退出并未交付文件，搜索路径也未取得测试文件。
- `dev.morrow.hmos` 产品调试包已在两台 API 26 x86_64 模拟器上安装并打开概览和草稿列表。ARM64 实机运行和正式签名仍待验证。

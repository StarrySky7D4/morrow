# v95 单次 HTTP 转发任务

2026-12-03 的调试版为 `0.1.0-hmos-dev.85` / `1000085`。对照 Windows test.58 发布源码 `fb901c5beeb2024ca0d0773667f943fe42e7c386`，在「网络与文件访问」增加「HTTP 任务」。表单可选已批准端点和允许的方法，填写相对路径、普通请求头、UTF-8 或 Base64 正文与超时。提交时核对完整目标。任务结束后可明确读取一次响应，确认结束后保留最近五条会话记录。 [Flutter HTTP 任务源码](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/http_task_manager.dart)

## Rust 复用

- 在现有 Wasmi 任务解释器中加载原版 `morrow.http.forward.v1` 插件，沿用共享 Rust 的 HTTP 请求和响应帧。每次任务只接受一次与用户提交逐字节一致的调用，响应按原帧校验。 [Windows 任务宿主](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/workbench_host/src/http_tasks.rs) · [Windows 插件源码](https://github.com/StarrySky7D4/morrow/tree/fb901c5beeb2024ca0d0773667f943fe42e7c386/plugins/http_forward)
- 启用状态、权限、包摘要和端点版本在发送前统一核对。后台线程遵守方法、请求与响应额度、帧预算和超时，按所选源解析并固定连接地址，关闭代理、重定向和重试。已发出且取消或失去结果的请求显示远端结果未知。 [Windows HTTP 客户端](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/network_node/src/client.rs)
- 任务身份和响应保存在当前会话。进程异常退出后的持久化核对、凭据调用、SSE 实时预览及其他 I/O 宿主仍待迁移。

## 模拟器验证

- Pura X View2 与 TripleFold 均使用 dev.84 已导入的 Windows 原版 HTTP 转发包，插件包 SHA-256 为 `91BB36D60896870932787B6F00EF05B90C5920317F3CB105BD91D241847B7139`。独立验证包预填本机测试地址和期限，真实端点批准、请求确认和结果读取仍通过应用界面完成。最终产品包检查确认未包含预填的测试地址。
- 窄屏读取 HTTP 429，宽屏读取 HTTP 302。两台均展示重复响应头与原始正文。每台各确认发出两次请求。第一笔读取结果，第二笔在途取消。服务端确认读取、确认结束和 302 重定向均未增加请求。取消时服务端观测到连接提前关闭，界面显示远端结果未知并保留上一条记录。
- 首轮设备请求已到达服务端，页面仍显示初始等待状态。将任务控件改为订阅当前任务快照后，两台复测通过。
- 两台均已停用测试端点并撤销测试插件权限，随后安装最终产品调试包，验证概览、草稿和 HTTP 任务入口。两台运行设备均为 API 26 x86_64 模拟器。ARM64 真机、正式签名及真实 HTTPS 请求待验证。

## 构建与回归

- 239 项 Rust 主机回归通过，20 项跳过。新增回归核对同源 302 不跟随、重复响应头和二进制响应字节。首轮旧端点测试仍期望对所有 I/O 插件返回运行时不可用。更新为核对其不匹配的插件 ABI 后通过。
- ArkUI 与工具回归 1,478 项通过。首轮 HAP 编译发现组件方法名与 ArkUI 的属性名冲突，修正后构建成功。
- ARM64 与 x86_64 原生库、API 26 产品调试包编译通过。最终产品包 `dev85-http-task-final.hap` 为 44,584,360 字节，SHA-256 `C8C5FA16863A0F0ABA3B9654085F1DF6D18CE56AA510B0425D1CC4B777C1170F`。产品包与模拟器验证包的两种架构 `libmorrow.so` 排除 ELF 构建标识后逐字节一致。
- 共享 Rust 源码与 dev.84 一致。日志、设备快照与调试包保存在本地 `hmos/.build/v95-http-task/`。

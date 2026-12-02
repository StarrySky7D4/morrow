# v107 / dev97 服务运行状态刷新

2026-12-03 · `0.1.0-hmos-dev.97` · `1000097` · `codex/ArkTsUI`

## 复现与修正

- dev.96 隔离包在 Pura X View2 浏览 Download 时，`file_manager_service` 和 `com.huawei.hmos.filemanager:sysPicker/filePicker` 先后在 `libarkdata_db_core.z.so` 崩溃。06:48:26 CST 的两份系统故障日志记录了 `SIGSEGV`。Morrow 收到的选择结果为空。[dev.96 验证](../v106/validation.md)
- 把同一合成证书和私钥放到 Documents 后，dev.96 诊断包通过系统选择器将二者传给 Rust，原生回执确认私钥匹配。运行页的 TLS 提示与运行详情却继续显示首次传入 ArkUI Builder 的值。启动后可复现停留在「正在绑定监听地址」。
- dev.97 让配对提示、阶段、地址、用量和停止控件直接读取当前 ArkUI 状态。证书选定后提示继续选择私钥，文件错误显示在面板开头。

## 构建与范围

- API 26 未签名调试 HAP 含 ARM64 和 x86_64。`dev.morrow.hmos` 为 49,309,436 字节，SHA-256 `a903c714e3c46af89d7fe49c7e9237e69219d94d2b08887307e1ea5ef7f05aba`。隔离包 `dev.morrow.hmos.servicerunfixture` 为 49,309,508 字节，SHA-256 `6fb77ed299318912396f298bf6800c317f853a2b2843b64dce4d273d46da8a9e`。
- 两个架构复用 dev.96 的 Rust 静态库，已分别比对字节。ArkTS 界面及工具测试 1478 项通过。Pura X View2 和 TripleFold 均安装标准调试包，并打开工作台、草稿和服务运行页。
- Pura X View2 的隔离包使用 Windows SDK 原版 echo 插件。通过 Documents 选择合成证书和私钥，界面依次显示证书已选、配对成功及 `127.0.0.1:18716` 正在监听。信任本轮证书的客户端实测无令牌 `401`、结果未找到 `404`、调用与原样重放及结果查询均为 `200`、同键改正文为 `409`。界面计入 5 次获准请求和 1823 字节。
- 首次 dev.97 驱动读取时阶段文字已滚出屏幕，后一次误按插件执行次数核对配额。最终实测露出状态并按处理的获准请求数核对。显式停止后界面显示「已停止」，客户端再次连接失败，点击「确认结束」返回配置页。测试端口转发已清除。

本轮留存 Download 的系统选择器崩溃证据，HTTPS 实测从 Documents 完成。受保护的服务端身份、服务出站资源、后台运行资格、非回环访问及 ARM64 真机仍待迁移或验证。

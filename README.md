# Morrow · 明隙

**简体中文（默认）** · [English](docs/readme/README.en.md) · [Русский](docs/readme/README.ru.md) · [Français](docs/readme/README.fr.md) · [Deutsch](docs/readme/README.de.md) · [Español](docs/readme/README.es.md) · [日本語](docs/readme/README.ja.md) · [한국어](docs/readme/README.ko.md) · [Português](docs/readme/README.pt.md)

留一点空间给明天的想法。

Morrow（明隙）是本地优先、卡片化的灵感工作台，正在向全平台插件架构演进。项目原名 daemon，代码包名为 `morrow_studio`。Windows 当前由 Flutter 提供界面、Rust 宿主与受限 Wasm 插件处理工作台业务；Web 在浏览器本地运行 Rust/Wasm，Android 已有隔离服务工作台预览。完整平台功能对齐仍在进行。

[打开 Web 预览](https://starrysky7d4.github.io/morrow/)：无需安装，工作区和附件原件保存在设备的浏览器存储中。已验证 Chrome 和 Windows Edge 的保存、刷新恢复与附件下载；完整功能边界与最新构建验收状态见 [Web 进度表](docs/WEB_PARITY.md)，发布方式见 [部署说明](docs/WEB_DEPLOYMENT.md)。

## 下载与兼容性

升级前请查看 [0.1.x 已知问题与使用限制](docs/KNOWN_ISSUES_0.1.x.md) 和 [Windows 内容库迁移说明](docs/MIGRATE_LIBRARY.md)。

最新公开下载版：**0.1.9-test.58+62**，桌面安装包提供 **Windows x64 测试预览版**，不是稳定版。下载 Windows ZIP、对应源码 ZIP 和 SHA-256 清单；完整解压后运行 `morrow_studio.exe`，保留所有 DLL、宿主、`data`、`plugins` 与许可文件。

[下载 test.58](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.58-windows-prebuild.1) · [test.1 兼容测试版](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.1)

`test.1` 是 `0.1.x` 最后一个兼容原有数据类型的测试版。后续 test 版本推进重写，可能包含破坏性变更；架构与数据模型锚定并完成验收后发布 `0.2.0`。旧 test.1 数据不会自动导入或覆盖。升级前备份内容库与原保护文件；保护文件绑定 Windows 用户，仅复制数据库不能完成跨账户迁移。

## 可以做什么

- 卡片与内容：灵感、项目、实验记录、收藏、搜索、清单与删除撤销；Markdown 编辑与预览，附件保留独立副本。
- 富内容捕捉：文字、截图、文件、Office 富文本与表格；复杂或私有格式可能降级为预览／附件，不保证复现原软件的全部排版。
- 外观：磨砂、超透、液体玻璃；默认、纯色、纹理与透明画布；主题色彩色罗盘与每个组件／卡片的独立设置，支持减少动画。
- 媒体：图片、GIF、视频背景，本地音乐、歌词与悬浮提示。格式支持取决于平台与解码器；Web 透明背景透出网页背景，不是系统桌面。
- 布局与语言：响应式内容布局、独立设置页；中文、英文、俄文、法文、德文、西班牙文、日文、韩文和葡萄牙文。
- Windows 内容保护：Rust 核心统一保存、审计封存、内容库快照、原身份备份与恢复；同身份并发占用受限。

## 已发布 test.56 的优化与验证

test.56 增加卡片、小组件、任务与音乐列表的右键操作、卡片排序与拖拽、tips 逐条编辑及独立主题插件；修复宽屏瀑布流重排、筛选原位更新与安全关闭。发布记录包含 60 项 Flutter 回归、4 项原生集成及 17 项 Windows 实机布局回归。正式界面的完整自动保存尚未完成，详见 [test.56 发布说明](reports/0.1.9-test.56-release.md)。

### test.55 历史优化与验证

test.55 新增七种外观风格与深度调节，完善控件动画和组件间距；修复设置保存与字体应用，改进安全后台关闭，并提供草稿恢复基础。

### test.54 历史优化与验证

test.54 合并重复开库校验、以有界并行计算证据，并在同一校验事务内复用证据大小和归档摘要。每次开库仍完整校验；不改变存储格式或内置插件包，不引入跨启动验证缓存。

最后一轮读取优化与上轮并行版各进行四次交替启动：同机约 100 MB 库副本的加载遮盖移除中位数从 2.222 s 降至 1.299 s（Dart 入口起）。副本注册可能预热文件缓存，这不是清空缓存后的冷启动保证。Core 568、Audit 97、真实宿主集成 2 项通过；Core 另有 1 项既有忽略。具体条件与限制见 [test.54 发布说明](reports/0.1.9-test.54-release.md)。

## 从源码运行

修改工作台前可查阅[源码导航与定向回归](docs/WORKBENCH_SOURCE_MAP.md)，按功能定位 Flutter、Rust 宿主和插件运行时的对应模块。

根目录的 `pubspec.yaml` 固定 Flutter 3.50.0 stable（Dart 3.14.0），两条 Flutter CI 流程从这里读取版本。Windows 还需要 Visual Studio C++ 桌面构建工具与 Windows SDK、Rust 工具链，以及加入 PATH 的 Cap’n Proto 编译器。

本机的新 SDK 位于 `D:\build_cache\f350\flutter`，可在当前 PowerShell 会话将其 `bin` 目录放在 PATH 首位。Windows 预览包的入口为 `lib/main.dart`。需要核验原生无障碍遍历树时，按 [Windows 框架说明](tool/flutter_windows_semantics/NOTICE.txt) 准备隔离框架，并将生成的包配置传给构建和测试。

**从源码 ZIP 构建 Windows 应用**　将源码完整解压到较短的本地路径。在含有 `pubspec.yaml` 的根目录运行以下命令。首次构建需取得锁定依赖和原生媒体库。

```powershell
rustup target add wasm32-unknown-unknown
flutter pub get --enforce-lockfile
flutter build windows --release --no-pub --target lib/main.dart
```

构建结果位于 `build/windows/x64/runner/Release`。保留整个目录，从中启动 `morrow_studio.exe`。构建会从源码编译内置工作台和主题插件。

**从 Git 工作树制作 Windows 预览包**　在工程自己的 Git 工作树根目录运行以下命令，以生成包含当前源码的归档并执行集成检查。

```powershell
flutter pub get --enforce-lockfile
rustup target add wasm32-unknown-unknown
pwsh -File tool/build_rust_workbench_windows.ps1
```

沿用现有版本的工作台和主题插件时，分别设置 `MORROW_RETAINED_WORKBENCH_PACKAGE`、`MORROW_RETAINED_THEME_PACKAGE`，并用对应的 `MORROW_RETAINED_WORKBENCH_SHA256`、`MORROW_RETAINED_THEME_SHA256` 提供[资格台账](docs/qualification/current.json)记录的摘要。Windows 构建会重新编译插件，并核对实际装入发布目录的包字节。

打包产物不可覆盖；使用新版本或新的输出目录，`-RefreshArtifact` 不再允许覆盖。分发时必须保留完整运行目录。Web／Android 的构建和验收范围见平台文档，不以 Windows 构建结果替代。

开发与基础检查：

```powershell
flutter run -d windows
flutter run -d chrome
flutter analyze
flutter test
flutter build web --no-web-resources-cdn
```

## 架构、SDK 与后续工作

目标架构为 Flutter／Dart 界面、可移植 Rust 核心及可替换插件执行后端。运行期边界采用固定契约；持久化与自有交换采用 Protobuf＋LZ4。C／C++／Rust SDK 与声明式插件 UI 正在推进，暂不支持 TS／JS 插件，也不要求动态 Dart 插件。

完整 SDK 尚未冻结，SDK26／G04 仍为 OPEN。已接入受管 HTTP／HTTPS 请求、有限 API 服务节点与 TLS 身份管理；源码包含 C／C++／Rust 实验 IO SDK、项目模板和原包真实 HTTP 验证。当前目录 owner、类型化 WebSocket／SSE 载荷库及目录／blob 编解码的 Windows 限定资格见 [项目当前状态](docs/PROJECT_STATUS.md)，不能作为真实 TLS／API 或生产通路验收。这些源码增量不属于公开 test.56 包。新目录profile的真实三语言guest与产品资格、完整入站服务产品资格、条件 Replace、系统选择器人工验收、完整文件系统、跨重启核对与跨平台资格仍待完成。详见 [插件系统当前状态](docs/PLUGIN_SYSTEM_STATUS.md)。开库仍扫描全量历史；完整读取／计算流水线、历史分层与自动清理尚未实现。

## 文档

- [2026-10-21 当前卡点与调用链结论](reports/reconstruction-2026-10-21/morrow-blockers-callchains.md)
- [2026-10-21 可视化分析网页（下载后打开）](reports/reconstruction-2026-10-21/morrow-blockers-callchains.html)
- [项目当前状态（统一入口）](docs/PROJECT_STATUS.md)
- [test.56 发布说明与验证](reports/0.1.9-test.56-release.md)
- [开发看板与后续任务](docs/DEVELOPMENT_BOARD.md)
- [未来架构路线](docs/FUTURE_ROADMAP.md)
- [功能迁移与容量边界](docs/TEST1_RUST_PARITY.md)
- [C／C++／Rust SDK](sdk/README.md)
- [插件 UI 对接设计](docs/PLUGIN_SDK_AND_UI.md)
- [富内容捕捉与格式范围](docs/RICH_CAPTURE.md)
- [Android 构建](docs/ANDROID.md)
- [重命名兼容策略](docs/RENAMING.md)
- [历史 README 与阶段记录](docs/history/README-before-test54.md)

详细设计和验证报告目前主要为中文；各语言 README 提供一致的当前版本入口，译文尚未经母语使用者全面审校。

## 许可证

从 `0.1.9-test.2` 起，第一方代码、SDK、文档、配置与素材采用 **AGPL-3.0-only**。test.1 及更早发行版保留原 Apache-2.0 许可；第三方内容保留各自许可。预构建包附带许可证、版权声明与对应源码入口。

[AGPL-3.0-only](LICENSE) · [NOTICE](NOTICE) · [Third-party licenses](packaging/THIRD_PARTY_NOTICES.txt)

<details>
<summary>开发历史与阶段性验收记录</summary>

<!-- MORROW-LOCAL-ACCEPTANCE-20261113-BEGIN -->
## Windows 验收进展（2026-11-13，已暂停）

按用户要求暂停，并同步当前开发快照。冻结候选 `2375d9ed341fa9549506f8df44b2be571b9ea6a6d55651fa1a47baebed93ee75` 的 L0／L1／L2／L3、原 47 步／九组门槛及部分 P2 拒绝路径已有证据；当前 SDK 目录观察 47 项验证和原生八场景独立复核通过其限定范围。默认 DACL 的 C／S 冷编译完成，实机用例尚未派发。

SDK4700 已读到到时结束、0 条记录和清理完成，但一次“确认任务结束”的点击效果尚未证实，原窗口保留。case4900 的 Unknown 现场已完成完整检查点校验；不把后续通过结果用于关闭历史 Unknown。注册 VM 为 2 台，上限 4 台，缓存仍位于 `D:\build_cache`。

完整 P2／P3、编辑器持久化、SDK26、G04、SDK_FREEZE 和发布门槛仍未关闭；`source_accepted=false`、`release_eligible=false`。详见 [暂停交接](docs/qualification/PAUSED_WINDOWS_20261113.md)、[资格台账](docs/qualification/current.json) 和 [HTML 进度报告](reports/project-progress-2026-10-26/index.html)。下方历史报告保留各自日期和证据范围。
<!-- MORROW-LOCAL-ACCEPTANCE-20261113-END -->

<!-- MORROW-PROGRESS-20261024-BEGIN -->
## 完整项目进度汇报（2026-10-24）

**[HTML 完整展示](reports/project-progress-2026-10-24/index.html) · [阅读说明与证据范围](reports/project-progress-2026-10-24/README.md) · [结构化数据](reports/project-progress-2026-10-24/report-data.json)**

报告固定于产品快照 `1eaf699a`，覆盖12个模块、26项SDK能力、10道门槛及19个证据入口。HTML下载后可离线打开，支持搜索、筛选和打印。
Windows case041原47步/九组已限定通过；P3组合与人工输入、三语言SDK均有新增实测。
完整P2/P3与SDK26/G04/SDK_FREEZE仍开放；case042保留Unknown，项目继续暂停，`source_accepted=false`、`release_eligible=false`。
下方10月21日及更早记录保留历史范围；其中受限启动、只读恢复和历史维护等旧结论，应结合新报告中的后续证据阅读。
<!-- MORROW-PROGRESS-20261024-END -->

<!-- MORROW-BLOCKERS-CALLCHAINS-20261021-BEGIN -->
## 当前开发结论与调用链（2026-10-21）

审查分支为 `codex/local-continue-20261020`，固定源码基准为 [`f8ef33ec`](https://github.com/StarrySky7D4/morrow/commit/f8ef33ec091a82d68f3c2745dde950f8762d8878)。当前主要卡点分为三条独立推进线：

- **Windows 受限执行：**R 已创建，但在打开自身主令牌时报告 `OpenOriginalToken / AccessDenied`；实际拒绝子机制尚未证实，L1 仍为 Unknown。
- **完整资源退役：**native、registry、SDK、factory、account/setup 的可证明干净拒绝与额度归还尚未贯通；局部关闭不等于整次尝试已清理。
- **编辑器恢复：**正式保存、S1→S2 与只读恢复已有实现；可编辑重启、退役预检及部分 ACK/close 恢复分支、256 个历史 journal 身份的维护仍待闭合。

**报告入口：**[结论与四张调用图（Markdown）](reports/reconstruction-2026-10-21/morrow-blockers-callchains.md) · [完整可视化网页（HTML）](reports/reconstruction-2026-10-21/morrow-blockers-callchains.html)。HTML 为自包含文件，下载后用浏览器打开即可查看，无需构建或外部脚本。

本次为源码只读审查与既有证据归档，不新增产品通过结论。`source_accepted=false`、`release_eligible=false`；SDK26／G04／SDK_FREEZE 仍 OPEN。没有运行 Windows 验收或 CI；提交使用 `[skip ci]`。后续状态以 [资格台账](docs/qualification/current.json) 与 [本地续作记录](docs/qualification/LOCAL_CONTINUATION.md) 为准，以下较早检查点保留各自历史范围。
<!-- MORROW-BLOCKERS-CALLCHAINS-20261021-END -->

<!-- C28-SOURCE-CHECKPOINT-047-20261017-BEGIN -->
## Windows SDK 最新检查点（2026-10-17）

047 固定源码已同步。P／C／R／S 与六个测试目标编译通过，原虚拟机 288 项限定回归通过；47 步驱动编译及 62 项纯测试通过。部署／权限编排尚未冻结，A1 所需权限尚未申请或授予，实际 Apply／Restore 为 0。真实 47 步尚未执行，9 项门禁未通过。

五个应用 Release 角色编译通过，但最新 047 应用自检退出码 1，桌面合成及渲染面创建失败；执行环境为非交互 Session 0，交互桌面验收待完成。历史 036 通过结果不代表当前 047 通过。SDK26／G04／SDK_FREEZE 仍 OPEN，`release_eligible=false`。此次为开发分支更新，不创建标签或 Release。

[完整结果、限制与待办](reports/reconstruction-2026-10-17/windows-sdk-source-checkpoint-047.md)。
<!-- C28-SOURCE-CHECKPOINT-047-20261017-END -->

<!-- C28-SOURCE-CHECKPOINT-036-20261016-BEGIN -->
## Windows SDK 开发检查点（2026-10-16）

036 原生执行链源码已同步开发分支；原生库 53 项、SDK 40 项、harness 18 项指定回归分别通过。当前 Windows 应用五角色构建、3 项 Rust／Wasm／Flutter 集成、自检及约 140 毫秒普通窗口关闭通过。这些结果均为限定范围，不能替代生产受限执行、同次资源清理和完整虚拟机验收。

应用版本保持 `0.1.9-test.58+62`。SDK26／G04／SDK_FREEZE 仍 OPEN，`release_eligible=false`；历史失败与 Unknown 保留，不自动重放。扩展执行层延期；本次不创建标签或 Release。

[完整验证范围与待办](reports/reconstruction-2026-10-16/windows-sdk-source-checkpoint-036.md)。
<!-- C28-SOURCE-CHECKPOINT-036-20261016-END -->

<!-- C28-WINDOWS-REGRESSION-20261013-BEGIN -->
## Windows 安全执行链暂停检查点（2026-10-13）

按用户要求暂停开发与验收，整理源码和文档后同步现有开发分支 codex/windows-sdk-convergence-20261005；版本保持0.1.9-test.58+62，不创建标签或Release。实际提交与推送结果以Git回执及远端ref核验为准。

首跳私有桌面绑定、实际窗口站名和原runner退出观察已接入。634 harness／runner／setup实际重新生成，三个Cargo及外层退出0、双流EOF；636独立实际读回通过，648交付复核91份固定文件无漂移。2394叶含2392原叶＋两处桌面／client修补，20原锁保持；独立目录复用依赖缓存。637 helper测试7项通过，641复核通过，仅覆盖解析边界和自身窗口站只读查询，不证明沙箱账户权限。

643新虚拟机campaign仍失败：39个命令通过、一次Claim、一次native Start尝试，未获ACK。649确认同一runner在原库清理前以0xc0000142退出；具体DLL与权限根因未证实。桌面接线修补未解决当前初始化故障。原执行／owner保持Unknown，不重放；暂停时未结束原控制进程或恢复检查点。详见[643修补复验与暂停记录](reports/reconstruction-2026-10-13/windows-runner-desktop-regression-643.md)。

完整47步、basic文件／SID／网络见证、join／ACK、owner finish、factory release与正常owned cleanup仍待验；555正常路径未重跑，[565 RPC隔离](reports/reconstruction-2026-10-13/windows-startup-quarantine-acceptance-565.md)仅保留原限定PASS，业务UnknownRetained、normal=false、accepted=false。旧失败及历史Rust／Dart子集不升级。SDK26／G04、通用provisioning-home、namespace／持续reparse、全OS后代树与生产／跨平台资格仍OPEN，release_eligible=false，完整SDK未冻结。

恢复后先核对失败现场并验证目标账户的真实启动上下文，再决定隔离窗口站keeper方案；keeper尚未实现或测试，不放宽已有窗口站ACL。Agent会话层与安全执行层完成后准备预览，扩展执行层延期。
<!-- C28-WINDOWS-REGRESSION-20261013-END -->


<!-- C28-WINDOWS-PUBLICATION-BEGIN -->
## Windows 发布候选附注（2026-10-12）

Stage338 已完成一次离线、锁定依赖的 Windows 宿主／supervisor 受限构建。Stage341 已物理闭合，但业务为 `NOT_ACCEPTED`：stop 未报告 `Stopping`，所需 `Stopping → Reclaimed` 序列未完成；实际进程关闭、Process 策略恢复与独立连接释放已分别核对，不能替代该业务序列。

同句柄加载、祖先目录持续 reparse 防护、失败启动隔离与 sealed-basic 验收仍 OPEN；SDK／namespace 未冻结，`release_eligible=false`。详见[本轮限定状态](reports/reconstruction-2026-10-12/windows-key-publication-status.md)。

下方阶段 25／阶段 21 及更早内容保留各自历史范围；本附注不覆盖旧失败或 Unknown，也不构成 Release 声明。
<!-- C28-WINDOWS-PUBLICATION-END -->

<!-- C28-CURRENT-BEGIN -->
## 当前开发检查点（2026-10-10，C28 阶段 21 会话验证）

新版公开 Wasm 的宿主 metadata、测试编译、单次七步合成会话测试及外层验证均实际退出 0；1 项集成测试通过，原始输入、物理集合和完整新 Cargo home 守卫通过，结果完成独立读回。七步覆盖父子会话、事件、检查点和快照，另有两次任务 ABI 调用；使用普通合成 SQLite，不注册进程 provider，也不执行 Claim、原生 Start 或虚拟机操作。

新夹具以独立版本 `public-session-r2-v1` 接入公开 harness，SHA256 为 `cca04ebb2e787f69e84ec7260aca3e93ec895ec17b68afbb660e3c6896ae2f2b`，425,912 字节。历史 `SESSION_SHA`、旧资格检查器和收据解析保持不变；新增四项身份隔离测试尚未执行。1,654 文件的选定源码载体已完成物化与独立核对，原 20 份锁文件、60 份依赖清单未改变；这不是整个 Git 树的构建证明。

本次发布限定为七份夹具及资格源码文件、六处当前状态标记和本记录，应用版本保持 `0.1.9-test.58+62`。新生产 harness 根 lib/bin 编译与完整公开 Git 树构建均为 `NOT_RUN_PENDING_ROOT_BUILD`，不再因缺少 session 夹具而阻塞。阶段 18 的历史 Cargo 退出 0、外层退出 1 结果不变。原生 Start 的 Unknown 不重放；owner finish、factory release、cleanup/join、真实断连、Windows 生产沙箱及后续 11 项原始库测试仍待验收。`SDK26_G04=OPEN`，`release_eligible=false`，SDK 未冻结。

下一步执行已审核的新生产 harness 编译，再运行四项身份隔离测试；随后在明确授权范围内推进 Windows 生命周期复验。会话层与安全执行层验收后暂停准备测试预览，不等待扩展执行层。见[七步会话与公开夹具记录](reports/reconstruction-2026-10-10/windows-agent-sdk-c28-stage21-session.md)、[阶段 21 构建历史](reports/reconstruction-2026-10-10/windows-agent-sdk-c28-stage21.md)与[阶段 18 编译历史](reports/reconstruction-2026-10-09/windows-agent-sdk-c28-stage18.md)。下方内容保留历史时点。
<!-- C28-CURRENT-END -->

<!-- C16-CURRENT-BEGIN -->
2026-10-06 C16 本地实验性候选：新增可信 Rust Agent start/submit/poll/cancel/recover/acknowledge
入口，移动完整原 owner，沿用同 Core/Store/runtime/连接；每 import 维护原 owner。
借用执行与 scheduler 回收有界；真实 join 后仅同步唯一 Runtime 所有权可回收，别名保留 16 有界债务。
普通无沙箱、非 ProtectedSession 的封存 Rust Wasm＋实际 Windows worker 耦合 3 项通过；各组收据见报告，
不作为生产 GUI、真实受保护库/DPAPI 或生产沙箱资格。旧 SDK327/57、合同、Linux 与 C15 工件守卫通过。
接口仍 experimental，SDK26/G04 OPEN；未提交、推送、Release 或 CI，不代表正式 SDK 冻结。
见 [原生 owner 接口](docs/PLUGIN_AGENT_NATIVE_OWNER.md) 与 [C16 报告](reports/reconstruction-2026-10-06/codex-sdk-c16.md)；下方 C15 及更早内容保留其历史范围。
<!-- C16-CURRENT-END -->

<!-- C15-CURRENT-BEGIN -->
2026-10-06 C15本地候选：工作台完整会话插件管理已接独立admin协议/owner与设置界面，
借原Manager/持久catalog，保留原busy/lost/恢复门禁和顶层native管道，不改旧Core/IO。
admin10、owner18、旧host18/14/13/1回归分别通过；Dart18（含实际Rust五对向量互验
和原管道Busy路由）通过。新库strict Clippy、Dart fatal-infos/限定格式和Windows宿主check
通过；不是新OS执行/真实桌面/ProtectedSession资格。327/57/旧合同/Linux/封存工件保持。
实际native port借原runtime/worker、生产GUI、认证/sandbox、交互控制及全SDK26/G04仍OPEN。
没有commit/push/Release/CI。详见 [C15报告](reports/reconstruction-2026-10-06/codex-sdk-c15.md)；下方C14及更早内容保留其历史范围。
<!-- C15-CURRENT-END -->

<!-- C14-CURRENT-BEGIN -->
2026-10-06 C14本地候选：完整Agent wrapper持久catalog/approval接口已实现，原Manager撤销seam
和同原connection/freshadmission接线保持。新catalog18、Manager新3与其原6、原回归11/1/6、
旧managed/route/schema14/13/1分别通过；实际Windows新1通过（helper1过滤，sandbox=None）。
大包装不受原快照512KiB限制，static审批不恢复livegrant；保存故障/Unknown即时撤旧Core，
旧效果不重放。327/57/旧合同/封存工件保持；Workbench新协议/GUI、ProtectedSession/native
owner、认证transport、sandbox、交互控制/其他平台及SDK26/G04仍OPEN。未commit/push/Release。
详见 [C14报告](reports/reconstruction-2026-10-06/codex-sdk-c14.md)；下方C13及更早文字为各日期历史，不替代本条实际范围。
<!-- C14-CURRENT-END -->


## 当前开发检查点

<!-- C13-CURRENT-BEGIN -->
当前 C13（2026-10-06，本地未提交）：会话/进程新入口已接原 Catalog/Registry/Manager，
共用原实例限额、Control 与连接；基础包与完整 wrapper 仍独立批准，预算取交集。
新增 managed host 14、Manager 6、HostIdentity 3、真实 Windows managed Wasm 2 分别通过；
原 host 1+13、Manager 11+1、strict 6、process 18+5 回归另计，重复不累计。
修正提交前取消、effect 后 Unknown 与错配收尾；新 host strict Clippy/限定格式通过。
旧 327 SDK／57 冻结输入、wire/schema 与封存工件保持；新候选不继承旧冻结 pin。
完整 wrapper 持久审批、Workbench/ProtectedSession owner、sandbox/认证/其他平台仍
OPEN/NOT_RUN；SDK26/G04 未冻结。见 [C13 接线与实际边界](reports/reconstruction-2026-10-06/codex-sdk-c13.md)。
下方 C12 及更早检查点保留历史结果与当时身份；本轮现状以 C13 为准。
<!-- C13-CURRENT-END -->

<!-- C12-CURRENT-BEGIN -->
当前 C12 接口增量（2026-10-06，本地未提交）：已补会话 Rust/Wasm 客户端、类型化进程控制、
严格 single-import 组合运行入口和原 R2 执行权实时复验。process 合同 23、R2 客户端 10、
旧入口真实 Wasm 6、process 客户端 10、组合 host 14、运行入口 6、定向 runtime 回归 21、
原 R2 回归 106 分别通过，重复方法不累计。Windows 原生实际执行 7 项、纯注册表 3 项、真实 proposal Wasm→Windows→process Wasm 耦合 3 项分别通过；封存 Wasm 未重建，Unknown 不重放。
327 SDK／57 冻结输入及旧封存归档保持；新候选不继承旧冻结 pin。
原生 close-input／PTY resize 尚 Unsupported；完整 SDK26／G04、产品 GUI、受保护内容库、
OS sandbox、认证 transport 和其他平台仍 OPEN／NOT_RUN。详见 [C12 接口与限定证据](reports/reconstruction-2026-10-06/codex-sdk-c12.md)。

下方 C11 及更早日期的文字保留当时的身份、结果与未运行范围；本轮现状以 C12 为准。
<!-- C12-CURRENT-END -->

当前C11检查点（2026-10-06，本地未提交）：Windows R2接口106通过；原Linux R2归档已用新外层校验器通过封存核验，旧pin不变。真实新Rust/C/C++目录Wasm在原managed owner上12方法通过；原件与目录回归70、只读映射7分别通过。四Python组99通过/3 FIFO跳过，新构建门禁15通过。SDK327/冻结57保持；完整SDK26/G04、产品批准链、ProtectedSession、picker、真实Windows执行器与其他平台仍OPEN/NOT_RUN。详见[C11限定资格](reports/reconstruction-2026-10-06/windows-sdk-c11.md)。

### 历史C10检查点（2026-10-05）

本次开发分支更新收录C08–C10。C10已新增独立 `fs-directory-request-v1`、严格单import、包feature及只读discovery，复用原已批准selection和owner，不导出路径、句柄或新授权。Windows新Rust34（codec12/helper4/profile9/owner9）、既有回归191及frame5分别通过；Python33和两个原生C/C++消费者另计。新Rust Wasm仅编译通过，真实新Rust guest、C/C++ Wasm、Workbench产品／GUI、受保护Session与其他平台仍未验收。旧Core IO FileList保持Unsupported，SDK26／G04仍OPEN，无新Release。 [C10](reports/reconstruction-2026-10-05/directory-request-sdk.md)

## 开发进展（2026-10-05）

当前应用源码检查点为 **0.1.9-test.58+62**。目标开发支线为 `codex/windows-sdk-convergence-20261005`，代码基于 cloud `468ef2e` 及 C02–C07 增量。完整现状、证据和下一步以 [项目当前状态](docs/PROJECT_STATUS.md) 为准；[C07 限定资格报告](reports/reconstruction-2026-10-05/directory-owner-sdk.md)保存实际 Windows 验证边界。

C07历史限定验证：Windows 本地合成验证完成原 owner 通路 115 个方法（其中目录取消 7、目录 owner 14、原生目录 16，均已包含在 115 中）、原回归 42 个方法，以及网络 11 个程序的 100 个方法。原 42 方法回归保留 frozen-region 的 14 个过滤项和 remote-reader 的 1 个过滤项，子进程辅助程序不另计通过方法。这些数字不代表完整 SDK 或产品验收。

目录 capture／page／finish 已进入原受信任 IoWorker 队列，沿用原 Manager、runtime、instance、IoBinding 与 FileList 审批。时钟采样与授权验证在短原子步骤内完成，原生资源实际释放后才释放配额；Unknown 不自动重放，游标不回绕。独立版本的 WebSocket／SSE 类型化载荷库已提供 Rust、C、C++ 编解码接口及限定 Guest 验证，目录／blob 编解码与有界状态也已完成本地资格。

## 历史 C08／C09 限定记录

**SDK26／G04 仍为 OPEN，完整 SDK 未冻结。** 生产受保护 owner、工作区任务产品验收／GUI、系统选择器及祖先来源证明、生产受信任选择与秘密生命周期、新目录 request／import／feature／helper profile 协商、blob 持久历史、真实 TLS／API 和其他平台仍待完成或未运行。C08阶段原worker秘密factory已完成限定Windows资格（factory14／69filtered）；原owner115、原件42、网络100分别fresh通过，详见 [C08记录](reports/reconstruction-2026-10-05/directory-secret-factory.md)。C08新增尚未commit／push，已有文档提交772466保持；本次资格没有发布新安装包，也不构成稳定 SDK。

C09本地可信目录相对选择已获Windows限定验证，新20方法及原回归范围见 [C09报告](reports/reconstruction-2026-10-05/directory-selection-owner.md)；它仅保留原opened root至相对后代的句柄链，不证明picker、root以上来源或生产资格。Workbench宿主入口仅通过编译检查，工作区任务产品验收／GUI仍未运行，公开guest FileList和conditional Replace仍Unsupported。完整SDK26／G04保持OPEN；已推送检查点为772466，C08/C09改动仍本地未提交、未推送、未发布新版本。

</details>

# Android 构建

## test.58 ARM64 工作台模拟器验证（2026-12-12）

当前开发只使用 Android Emulator。源码为 `codex/android-continuation` 的 `1b1a3fc0df321dfa8db950b61c08335c45ca79f1`。普通工作台供交互使用，增加 `-AuditQualification` 后才会在独立资料库执行随包检查。两种构建默认都使用调试包名 `dev.starrysky7d4.daemon.preview`，请使用不同的 AVD 保存不同环境。

```powershell
rustup target add aarch64-linux-android wasm32-unknown-unknown
./tool/build_android.ps1 -Architecture android-arm64 -WithRustCore -AndroidWorkbench
./tool/build_android.ps1 -Architecture android-arm64 -WithRustCore -AndroidWorkbench -AuditQualification
$apk = 'dist/morrow-0.1.9-test.58-android-arm64-debug-rust-core-workbench-preview-audit-qualification.apk'
./tool/verify_android_workbench.ps1 -Serial emulator-5586 -PageSize 4096 -Apk $apk
```

用 `adb devices -l` 确认已启动的空白 AVD，按实际序列号替换示例。16 KiB 镜像使用 `-PageSize 16384`。脚本检查构建回执、包名、架构、ZIP 对齐和实际页大小，在安装前拒绝已有预览包的模拟器。它只观察本次启动的进程，分别核对首次创建和强停重开，保留应用数据和原有日志。两个 AVD 可依次复用同一 APK。

构建沿用 Flutter 3.50.0、Dart 3.14.0、NDK `28.2.13676358` 和 Cap’n Proto 编译器。本机使用已准备好的 Flutter Maven、媒体、Cargokit 和 Cargo 缓存，跨盘构建增加 `-Offline -DisableKotlinIncremental` 和本机 Maven 初始化脚本。详见下文的[媒体预取](#预取-android-媒体库)。从 `1c2e703e` 起，ARM64 Rust 预览会用锁定的 Irondash 0.5.5 源码重新链接原生库，Gradle 同时为 Rust 核心、宿主和执行器设置 16 KiB 对齐。无需单独替换 Irondash，也不会覆写上游签名缓存。未启用 Rust 核心的旧入口仍保留原构建行为。

### 产物和启动记录

普通工作台和验证包均为 `0.1.9-test.58-preview`，版本码 2062，minSdk 24，targetSdk 36。两包均通过 APK v2 调试签名、`zipalign -c -P 16 4` 和 11 个 AArch64 ELF 的 `LOAD` 及 GNU RELRO 检查。[Android 页面大小说明](https://developer.android.com/guide/practices/page-sizes)

| 包或模块 | SHA-256 |
| --- | --- |
| 验证包 `.preview` | `e665b339097e50a4d3f03655bc272badd75b7695f17ab0500a0211bd487d9d3d` |
| 普通工作台，本机调试后缀 `.armflow` | `b397df52c3cf502480d7c609f6618c085e0bdddc97231b29e46f133ed507d64c` |
| `morrow_codex_assist.wasm` | `6f36fa20cd80b4b4b659a5e9809b38000c7a0dfd481e186cff601c0f1bb80ded` |
| `morrow_http_forward_plugin.wasm` | `b1bd7435f6d67d817462ec43ca0a728b0dcdc0c5bae7221ca55c87fd0fc2477e` |
| `morrow_workbench_plugin.wasm` | `0c5910e01d1bbbebe148b409a20bb94741ad2ac8f0b8c683c6e048afec024ac6` |

在两包的 `libmorrow_android_host.so` 中逐字节核对了这三个模块，`libmorrow_android_runner.so` 中也核对了 Codex 和工作台模块。普通包另用本机 Gradle 初始化脚本修改调试后缀，便于与验证包并存。

启动环境均为 API 36 Google APIs x86_64 r7，使用 `libndk_translation.so`，包管理器选择 `arm64-v8a`。以下记录使用同一份验证包。

| AVD | 实测页大小 | 进程与结果 |
| --- | --- | --- |
| `Morrow_API36_ps16k` | 16,384 字节 | PID 15076 创建通过，PID 16074 重开通过。宿主 UID 10216，两轮隔离 UID 为 99042–99060 和 99061–99068。 |
| `Morrow_API36_clean4k` | 4,096 字节 | 两个 AVD 并行时，PID 3180 的第二次隔离调用在 `AndroidIsolatedRunner.exchange` 等待 15 秒后超时。保留原库并单独运行，PID 5915 重开通过，宿主 UID 10216，首次完成任务的隔离 UID 99003。 |
| `Morrow_API36_verify4k` | 4,096 字节 | 在另一个空白 AVD 上使用上面的脚本。PID 3635 创建通过，PID 6458 重开通过。宿主 UID 10216，两轮隔离 UID 为 99001–99019 和 99020–99027，日志中共 27 次确认拒绝读取宿主私有文件及连接环回套接字。 |

验证内容包含 Rust ABI、卡片写入与附件、版本化编辑和 TaskId、旧卡复制重试、隔离 Codex 转换和歌词、凭据、端点审批、HTTP 与实时 SSE、响应超限及超时。首次 16 KiB AVD 启动曾出现系统界面无响应，等待后恢复。4 KiB 并行运行中的超时保留为失败，未延长插件的执行期限。这里没有覆盖共享内存映射回收、多域调度、后台恢复和渠道发布验收，详见 [AND-01–06](ANDROID_PLUGIN_RUNTIME.md#5-and-0106-实施任务)。

### Codex 长对话、传输限制和升级恢复

Android 的 Chat Completions 连接新增「请求关闭思考输出」，默认关闭。模型支持时可主动启用，向提供方发送 `reasoning_effort=none`。关闭后省略该字段，Responses 和原有默认配置保持不变。[Ollama 接口说明](https://docs.ollama.com/api/openai-compatibility)

以下交互在 16 KiB AVD 的前一份普通工作台包上完成，SHA-256 为 `5328cc272662c75f2a537bbe1873d84b4dfca384c9f8d63276858b20214d80d3`。

- 环回服务返回 65,536 字节 SSE 时完整结束，65,537 字节时保留预览并提示数据超限。服务端等待 34 秒的用例触发 30 秒超时，界面提示服务可能仍在处理。两种失败都将远端结果保留为未知。另两次请求分别核对开关开启和关闭时的请求字段，五个用例均只收到一次 POST。
- 通过 ADB 端口转发直连本机 Ollama 的 `qwen3:0.6b`，无中间程序改写请求。输入 18,878 字符，模型回复 452 字符，命中原文中段及末尾标记。首次抓取界面时键盘遮住部分内容，收起后核对了同一次回复。强停重开后问题和回复摘要一致，模型仅收到一次 POST。
- 关闭开关后，在另一个合成会话中验证取消删除会保留草稿和记录，确认删除只移除选中会话。随后用表中 `.armflow` 包覆盖安装，PID 16724 恢复了原会话、两个标记和已关闭的开关。问题、回复及另外四条测试记录逐字核对一致，无额外请求。

相关八个 Dart 文件静态分析通过。Codex 传输、会话存储、卡片、文档、界面及 HTTP 任务测试有 40 项通过，两个需要 Windows PDF 辅助程序或原生插件包的用例跳过。另有 16 项 Android 布局、共享界面、主题颜色及画布测试通过。

### Windows 对照（2026-12-12）

对照 [Windows test.58 预览](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.58-windows-prebuild.1) 的 `fb901c5b`，Android 工作台已在模拟器上验证 API 模型选择、长输入、流式回复、卡片与附件引用、会话管理和重启恢复。下文分别记录 45,531 字符的环回分页、各格式附件及本机模型的验证范围。Android 当前使用 API 连接，本轮没有使用桌面登录或远端提供方。[Windows 验收单 #3](https://github.com/StarrySky7D4/morrow/issues/3) 仍开放，SDK4700 的历史 ACK 保持 `Unknown`。

## 模拟器开发（2026-12-11）

当前 Android 开发与日常验证使用 Android Emulator。Windows 上的开发 AVD 为 `Morrow_API36_x64`，系统镜像为 API 36 Google APIs x86_64（r7），页面大小为 4 KiB。模拟器使用 WHPX、4 GiB 数据分区和宿主 GLES。最初的 SwiftShader 配置下宿主进程退出，使用 `-gpu host -feature -Vulkan` 后完成启动复测。[Android Emulator 图形排错](https://developer.android.com/studio/run/emulator-troubleshooting)

- `test.58` x86_64 调试包为 `dist/morrow-0.1.9-test.58-android-x64-debug.apk`，版本码 `4062`，SHA-256 为 `a429cce6e59810a1fb1866aa30e3781d8298873d2f6544f4cbe62fcc1353e18e`。APK v2 签名、ADB 安装、冷启动和首页渲染均已验证。AVD 刚启动时首次 `am start -W` 超时，复测冷启动为 4.945 秒，恢复 x86_64 包后再次冷启动为 2.857 秒。
- 16 KiB 对齐的 ARM64 候选包也已通过同一 AVD 的 `libndk_translation.so` 安装并渲染首页。`am start -W` 等待超时，系统随后记录 15.502 秒显示首页。运行环境仍是 4 KiB x86_64 AVD，16 KiB 结论来自下文静态检查。复测后已恢复 x86_64 开发包。
- 用 x86_64 开发包创建了合成卡片 `MorrowEmulatorSmoke20261211`，结束应用进程并重新启动后确认卡片仍在首页。这次重启的 ADB 等待超时，Android 系统记录 23.835 秒显示首页。
- 使用锁定的 Cargo 依赖和 NDK `28.2.13676358` 将 `morrow-core` 构建成 x86_64 Android 动态库。同一 AVD 上的独立进程通过 `dlopen` 加载该库，验证了既有 C ABI 的缓冲区分配、字节读写和释放。Flutter 随包加载及唯一内容宿主接入待实现。

使用 `tool/build_android.ps1 -Architecture android-x64` 生成日常开发包。AVD 启动后，通过对应的 ADB 序列号安装并检查冷启动。本机专用 AVD 的序列号为 `emulator-5580`。

```powershell
adb -s emulator-5580 install -r dist/morrow-0.1.9-test.58-android-x64-debug.apk
adb -s emulator-5580 shell am start -S -W -n dev.starrysky7d4.daemon.preview/dev.morrow.morrow_studio.MainActivity
```

### 随包 Rust 核心预览

在开发机安装 Rust、目标标准库和 `capnp` 编译器后，用 `-WithRustCore` 生成包含 `libmorrow_core.so` 的预览包。Gradle 采用项目固定的 NDK 和 Cargo 锁文件，按 APK 所选 ABI 编译。`-Offline` 同时传给 Cargo，设置 `CARGO_TARGET_DIR` 可复用指定的 Cargo 缓存。

```powershell
rustup target add x86_64-linux-android
./tool/build_android.ps1 -Architecture android-x64 -WithRustCore
adb -s emulator-5580 install -r dist/morrow-0.1.9-test.58-android-x64-debug-rust-core.apk
adb -s emulator-5580 shell am start -S -W -n dev.starrysky7d4.daemon.preview/dev.morrow.morrow_studio.MainActivity
```

预览入口通过现有 Dart FFI 绑定验证 Cap’n Proto 消息往返，包括大于 `2^53` 的修订号、中文标题和缓冲区释放。x86_64 和 ARM64 预览均通过 APK v2 签名校验。两包在同一 API 36 AVD 上验证了应用进程内的 ABI 检查、首页渲染和覆盖安装后既有合成卡片可见。ARM64 使用转译，`am start -W` 超时后观察到首页渲染。新增核心库在两种架构下的 ELF `LOAD` 段均为 16 KiB 对齐。预览仍使用现有卡库，唯一 Rust 内容宿主接入属于 AND-02。

### Android 受保护内容库验证

```powershell
./tool/build_android.ps1 -Architecture android-x64 -WithRustCore -AuditQualification
adb -s emulator-5580 install -r dist/morrow-0.1.9-test.58-android-x64-debug-rust-core-audit-qualification.apk
adb -s emulator-5580 shell am start -S -W -n dev.starrysky7d4.daemon.preview/dev.morrow.morrow_studio.MainActivity
```

验证包使用独立的 `no_backup/rust-audit-qualification-2` 和专用 Keystore 别名。Kotlin 用 Android Keystore 的 AES-GCM 密钥保护 Ed25519 种子，并持有 `FileChannel` 独占锁直至 Rust 完成封存并关闭数据库。种子由 Kotlin 直接交给 JNI，Flutter 通道只接收验证结果。首次模拟器尝试中，Rust 标准库文件锁返回 I/O 错误，现场保留在首个验证目录。[Rust Android 文件锁记录](https://github.com/rust-lang/rust/issues/148325)

API 36 x86_64 AVD 已验证首次创建一张合成卡、提交一个操作、封存一个事件、冷启动后核对同一条记录，待封存队列为零。暂时移开加密密钥文件时拒绝打开，数据库摘要保持一致，恢复密钥后重开通过。独立 Android 进程持有锁时，应用拒绝第二个所有者，数据库摘要保持一致，释放后原库可重开。

### Android 卡片工作台预览

```powershell
./tool/build_android.ps1 -Architecture android-x64 -WithRustCore -AndroidWorkbench
./tool/build_android.ps1 -Architecture android-x64 -WithRustCore -AndroidWorkbench -AuditQualification
```

第一个命令启用共享工作台界面。用户可在应用内创建 `no_backup/rust-workbench-audited`，之后启动时打开该库。第二个命令生成调试验证包，使用独立的 `no_backup/rust-workbench-qualification-3` 和专用 Keystore 别名验证合成卡片、附件和审计记录。

Android 在单一宿主线程上复用工作台的 Cap’n Proto 消息、卡片读取和外观配置读取。Kotlin 在整个 Rust 会话期间持有资料库锁。API 29 及以上的工作台预览可以创建和编辑配有附件的卡片，Android 界面负责本地筛选。日常调试包继续通过原入口读取旧卡库。

2026-12-11 在 API 36、4 KiB、x86_64 模拟器上完成调试 APK 签名校验、首次创建及冷启动重开。共享界面在两次启动中都显示了同一张已封存的合成卡片，卡片详情可打开。宿主拒绝了更改界面语言的请求，语言设置保持原值。应用运行期间，独立 SQLite 进程无法取得排他锁。普通工作台预览也完成了手动创建空库和冷启动重开。前后核对旧 SharedPreferences 文件的 SHA-256 一致。

工作台预览还使用 `wasm32-unknown-unknown` Rust 目标构建与 Windows 同源的 Studio 插件。Android API 29 及以上通过私有隔离服务执行 `studio.command`。可信宿主保留资料库，并校验回复对应的任务 ID、输入摘要和输出类型。隔离进程只接收本次调用的输入，插件仅能读取任务输入并返回结果。

API 36 模拟器已验证歌词从 `[00:01.25]` 解析为 1250 毫秒、结果返回 Flutter、旧卡库摘要一致，以及已有审计卡片继续显示。应用 UID 10216 与执行器 UID 99002、99003、99004 不同。调试验证包确认宿主可读取自己的合成测试文件，隔离执行器无法打开该文件或连接宿主的环回测试端口。Android 在解绑后结束了对应的隔离进程。查阅 [隔离服务设计](ANDROID_PLUGIN_RUNTIME.md) 了解后续运行域及发布验收范围。

文本写入使用工作台内置插件的 `workbench.command`，Android 宿主验证隔离回复、派生提交并封存审计事件。API 36 模拟器验证了创建后修订号为 1，编辑后为 2，原操作重试沿用回执，过期修订被拒绝。重开时验证持久化的执行证据和对应提交。模拟器上也通过新建和编辑对话框保存了独立的合成卡片。

附件通过 Android 系统选档暂存到应用私有目录，经可信宿主流式写入审计卡库。读取时校验已提交的附件字节并生成临时预览，系统另存从该预览复制到用户选定的位置。通过 API 36 模拟器的系统选档和另存流程验证了 60 字节文本附件，原文件和导出副本的 SHA-256 一致。

在审计卡库的旧格式卡片详情中选择「升级任务清单」，确认后将当前修订升级为带独立任务 ID 的格式。新旧格式共用卡片编辑器。升级后的任务单独保存，正文和附件在同一张卡片的版本化编辑器中保存。编辑保存结果待核对时，可打开待处理编辑列表。

API 36 x86_64 模拟器已验证同名任务升级后保留独立 ID，升级重试返回原回执，确认一个任务后另一个仍待确认。隔离执行器转换的富文本粘贴经可信宿主保存，冷启动读到相同正文、任务状态和来源修订号。验证卡的四次提交都带执行证据并已封存，待封存队列为空。手动通过工作台新建卡片、确认升级、用系统选档添加附件、添加任务及勾选完成。冷启动后任务仍为已完成，重新导出的附件与原文件的 SHA-256 一致。旧 SharedPreferences 文件的 SHA-256 一致。

在工作台导航中选择「复制旧卡片」，确认后将同一应用安装下的 SharedPreferences 卡片及本地附件复制到当前审计卡库。卡片保留原 ID、任务和收藏状态，复制后可逐张升级任务清单。源卡库和附件保留在原处，外观、字体和音乐设置仍由各自的存储管理。

复制前检查卡片 ID、附件路径、大小和摘要，并检查目标库冲突。每张卡的复制操作绑定原始卡片与附件摘要。中断后可再次选择「复制旧卡片」，已有回执的卡片会跳过，目标中的后续编辑仍保留。同一 ID 对应其他内容时停止本次复制。遇到无法读取的附件时，先在旧卡库里恢复附件，再重试。

在 API 36 x86_64 模拟器上，从旧 SharedPreferences 卡库复制五张卡。第一张提交后结束应用进程，冷启动后通过同一入口复制其余四张，第三次复制没有新增卡片。读回七条复制回执（五张旧库卡片、两张独立验证卡），均带执行证据并已封存，待封存队列为空。源 SharedPreferences 文件的 SHA-256 保持一致。独立验证卡还覆盖附件字节及正文链接、同名任务、收藏状态、冲突预检，以及重试时保留目标卡的后续编辑。

Android 工作台复用编辑草稿日志。草稿与已提交卡片分别保存，切到后台时尝试立即写入最新草稿。重新打开工作台后，从「检查待处理的编辑」进入「已保存的草稿」，可以检查正文和附件，再选择继续编辑。恢复使用新的编辑会话，并核对原保存操作及卡片修订号。有活动草稿的旧格式卡片需先结束该草稿，才能升级任务清单。

系统选档先将文件暂存到当前宿主的私有缓存，Rust 只接受该缓存内的草稿文件路径。草稿附件可通过系统另存。保存草稿的「导出恢复副本」通过系统文件选择器保存 ZIP，包含原始编辑文本与选区、草稿请求、捕获档案、附件字节和完整性清单。已结束草稿的历史记录可以另存为 JSON，包含草稿数据、版本证明和已释放附件的元数据。

API 36 x86_64 模拟器上，在新建卡片的草稿写入日志后结束进程。冷启动恢复了标题、正文及系统选入的附件，随后可提交为卡片。草稿预览的系统另存副本与原文件 SHA-256 一致。对已有版本化卡片重复冷启动、继续编辑和保存，核对保存操作已封存，并再次冷启动检查标题、附件和已完成任务。另验证了活动草稿会阻止旧格式卡片升级任务清单。

同一模拟器已通过系统文件选择器取消并重试草稿 ZIP 导出，确认取消时未创建文件且临时包已释放。保存后读取 ZIP 核对四个清单条目的大小及 SHA-256，标题、正文和附件均与原草稿一致。另存历史 JSON 后核对了格式版本、草稿记录摘要和附件元数据。

工作台预览随包携带与 Windows 同源的 `org.morrow.codex-assist` 0.4.0 插件。Android 宿主用包摘要和目录版本校验调用，隔离服务按模块 SHA-256 选择 APK 内的 Wasm。该插件提供卡片定义、会话提示词、卡片问答／改写／拆解／汇总请求及提案转换。API 36 x86_64 模拟器覆盖了全部七个入口，包括约 47.5 KB 的多字节问题、引用和卡片修订号、任务提案及过期目录版本拒绝。

Android 工作台宿主通过现有凭据协议保存 HTTP 授权头。应用私有的 Android Keystore 密钥用 AES-GCM 保护凭据，SQLite 只保存密文和版本等元数据，隔离插件无法使用该密钥。API 36 x86_64 模拟器通过了覆盖安装、替换、拒绝过期修订、停用和冷启动后解密的验证。修改密文或版本后均被拒绝，旧 `SharedPreferences` 文件的 SHA-256 一致。验证包使用独立资料库和合成凭据。

Android 预览也随包携带与 Windows 同源的 HTTP 转发 Wasm。端点审批通过工作台现有协议，绑定包摘要、目录版本、网络源和凭据引用。模拟器验证了带凭据的 HTTPS 端点保存、环回端点撤销、拒绝旧目录版本与不匹配包摘要，以及拒绝引用停用凭据。覆盖安装后重新启动，两个端点仍保持各自的授权和撤销状态。

Android 的 HTTP 任务由可信工作台宿主执行，沿用受限 HTTP 客户端和任务协议。宿主按照当前端点及凭据记录批准一次请求，联网工作线程持有请求字节，隔离卡片插件继续处理纯转换。API 36 x86_64 模拟器的独立资料库验证了带合成凭据的环回 POST、请求未结束时的 SSE 预览、任务读出和确认，以及重复提交拒绝。覆盖安装和冷启动均通过。

Android 从「外观」打开 Codex 会话，复用 API 地址与模型配置、对话流、卡片引用和会话管理界面。Android 的模型连接和会话文件保存在当前工作台的私有目录，API Key 由工作台凭据库加密保存。API 36 x86_64 模拟器在独立应用中通过了界面保存连接、读取模型列表、切换模型、逐段显示回复和冷启动恢复问答及未发送草稿。模型请求使用环回测试服务，冷启动时未重发。

Android 的 PDF 引用通过只读文件描述符把已导出的附件交给隔离服务。每次返回请求页的有界图像，API 35 起同时返回页内文字。API 36 模拟器通过界面导入双页 PDF、保存并引用卡片，把 24,543 字符的合成长草稿交给 Codex。Chat Completions 测试服务通过三轮调用读到了问题中段、卡片附件列表和 PDF 第 2 页的文字与图像。冷启动恢复了完整问答及对应的卡片引用，未重发请求。[Android PDF 页接口](https://developer.android.com/reference/android/graphics/pdf/PdfRenderer.Page)

同一模拟器从 Chat Completions 切换到 Responses，沿用已批准的端点与凭据，通过界面上传 DOCX、ODT 和 PNG 并引用卡片。Responses 环回测试服务经工具调用取得 DOCX 和 ODT 原文，收回的 PNG 与导入文件的 SHA-256 一致。界面在请求完成前显示首段回复。会话改名和归档后，冷启动仍可从归档列表恢复，并核对完整回复和原卡片引用。

#### ARM64 普通工作台的 Codex 会话与附件（2026-12-11）

从 `11646fca1c53e5ce2c74223936b813cad8c9ee39` 离线构建普通工作台调试包 `dev.starrysky7d4.daemon.armui`。SHA-256 为 `9a2af5ab0a2a1f32a3b664406eb9162d63dba481e4a7e3efc102c689d8293130`。APK v2 签名、ZIP 16 KiB 对齐及 11 个 AArch64 ELF 的 `LOAD`／GNU RELRO 检查均通过。安装在 API 36 的 4 KiB x86_64 转译模拟器上，系统为应用选择 `arm64-v8a`。

通过 Android 系统选档器将合成的 UTF-16 TXT、XLSX、PPTX、ODS 和 ODP 保存到一张卡片，再从 Codex 会话中引用该卡。Responses 环回服务确认请求采用界面选中的模型，并逐项核对五个文件名与读取结果，覆盖 Unicode 文本、XLSX 共享字符串和内联单元格、PPTX 幻灯片的数字顺序，以及 ODS 单元格和 ODP 幻灯片的正文。首段回复在服务端发送最后一段前已经显示。会话改名及归档后，结束应用并冷启动，从归档列表恢复完整问答、卡片引用及未发送草稿。服务端未收到重发请求。

同一流程在审计验证包内也通过了附件读取，但新增模型凭据后冷启动触发预置凭据的数量检查。这一失败已保留。普通工作台包使用独立应用 ID 和新建资料库完成了上述冷启动复测。

在同一普通 ARM64 调试包中，通过长文编辑器输入并读回 24,531 个 Unicode 码点的合成问题，包含中文和表情。通过系统选档导入双页 PDF 后引用卡片。Chat Completions 环回服务核对了问题首尾摘要、原文中段、返回的下一页偏移和末尾。PDF 两页分别返回预期的正文、页码和不同的图像，运行日志显示两次渲染均在与应用 UID 不同的隔离进程完成。界面在服务端发出末段前显示首段。冷启动后恢复完整问答和 PDF 卡片引用，原问题的 SHA-256 一致，服务端未收到重发请求。

按 Windows 预览发布记录中的长问题测试长度，另在 ARM64 长文编辑器中输入并读回 45,531 个 Unicode 码点。服务端按返回的偏移读取全部 19 页并逐字重组，原文 SHA-256 一致。最大请求体为 54,264 字节，低于该连接批准的 65,536 字节上限。界面显示了中间回复及最终结果。[Windows 预览记录](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.58-windows-prebuild.1)

同一 ARM64 工作台通过系统选档导入一张合成 PNG 并保存为卡片。通过 Chat Completions 和 Responses 在各自的会话中引用同一张卡，服务端检查了各格式的图像字段。两次收到的图片原始字节的 SHA-256 均为 `1010b1fd5d91fbcdad94762a6d84d4ecf0c1460889bdff101c0aec3e420f47bf`，界面均显示了完整回复。

#### ARM64 模拟器调用本机生成模型（2026-12-11）

同一普通工作台 APK 经 ADB 端口转发连接 Windows 本机独立运行的 Ollama，使用 `qwen3:0.6b` 对 18,878 个字符的合成问题做实际推理。模型按要求返回了原文中段和末尾的两个标记。默认启用思考输出的一个复测响应为 72,654 字节，超过连接的 65,536 字节响应预算，应用保留了部分预览并记录失败。

测试转发器按 Ollama 接口设置 `reasoning_effort=none` 后，使用相同问题和同一模型复测。实际响应为 45,495 字节，记录了 199 个回复增量和正常结束事件。应用保存了完整问题和最终回复，冷启动后两者的 SHA-256 一致，模型服务未收到重发请求。[Ollama 接口参数](https://docs.ollama.com/api/openai-compatibility)

在另一个会话中引用带合成核对标记的卡片。Qwen 实际发出 `morrow_read` 工具调用。Android 把引用卡片的内容作为工具结果提交到下一轮，模型回复中的标记与原卡片一致。

### ARM64 工作台调试验证（2026-12-11）

从 `e656ac56` 离线编译了启用工作台和审计验证的 ARM64 APK。验证包使用独立应用 ID `dev.starrysky7d4.daemon.armqual`，版本码 `2062`。APK 的 SHA-256 为 `aab8ff7671e9874007900a265a276132899928da6f2d500cdfc6c638c66349e2`。APK v2 签名、ZIP 的 16 KiB 对齐及包内 11 个 AArch64 ELF 的 `LOAD`／GNU RELRO 检查均通过。Irondash 沿用锁定源码重建的 16 KiB ARM64 动态库。[Android 页面大小检查](https://developer.android.com/guide/practices/page-sizes)

APK 通过 API 36 x86_64 模拟器的 `libndk_translation.so` 安装，系统选择 `arm64-v8a`，页面大小为 4 KiB。应用进程启动并通过随包 Rust 核心 ABI 检查。工作台第一次打开时报 `Invalid Android workbench reply size`，独立资料库只生成了保护种子和所有者锁，数据库尚未创建。另一份本地诊断包显式检查 JNI 启动返回值，确认返回了 `0`。

后续探针复现了 JNI 的 `ExceptionCheck` 误判。ARM64 转译层将有效的布尔值放在低字节，返回寄存器的高位也可能有值。提交 `d0d49b8b14faf3dd03979f72cb2a7e638714f6a6` 固定了当前 Android 工作区使用的 JNI 0.22.4 源码，并在 Android ARM64 上按无符号字节读取 JNI 布尔返回值。带修复的首个验证包因宿主 D 盘空间耗尽而触发 Keystore 持久化错误。腾出空间后使用新的验证应用 ID，原失败环境保留。

- 修复包 `dev.starrysky7d4.daemon.armqual4` 在同一模拟器上通过 ARM64 工作台首次创建和冷启动恢复。两次均通过随包 Rust ABI、审计卡片及附件、隔离 Codex 卡片转换、Keystore 凭据、端点审批和 HTTP/SSE 环回验证。原预览应用的 SharedPreferences 文件哈希保持一致。
- 修复包的 SHA-256 为 `84c06eddc9529171546866886c36ccd5ded9d4b8ed355eb368432da84adb0234`。APK v2 调试签名、ZIP 16 KiB 对齐和 11 个 AArch64 ELF 的 `LOAD`／GNU RELRO 检查均通过。实际运行环境为 4 KiB 转译模拟器。

## test.58 ARM64 调试预览（2026-12-10）

`codex/android-continuation` 提交 `887832aaac5c6c9e471f7708c6cc579781cfcb3b` 使用 Flutter 3.50.0、Dart 3.14.0、Gradle 9.3.1、AGP 9.1.1 和 Kotlin Gradle Plugin 2.4.10 完成 `:app:assembleDebug`。本次使用 Android Studio 的 JBR 25 和 NDK `28.2.13676358`。项目位于 C 盘、Pub 缓存位于 D 盘时，Kotlin 增量缓存报 `this and base files have different roots`。本次 Gradle 组装加入 `-Pkotlin.incremental=false` 后成功打包。

- 产物位于本地 `dist/morrow-0.1.9-test.58-android-arm64-debug.apk`，共 124,450,710 字节，SHA-256 为 `c9aa246b2b3e832cd54c7192f3e5f30fb06c5d2573929e2f314a13fed5968574`。
- 包名为 `dev.starrysky7d4.daemon.preview`，版本为 `0.1.9-test.58-preview`，版本码为 `2062`，minSdk 为 24，targetSdk 为 36。APK v2 签名、ZIP 内容及全部 8 个 ARM64 原生库已验证。
- Android 布局和共享界面回归共 16 项通过。ADB 尚未发现在线真机，安装和启动验收待执行。

### ARM64 16 KiB 对齐候选

上述调试包通过 `zipalign -c -P 16`，但其中 `irondash_engine_context` 0.5.5 的官方预编译库 `libirondash_engine_context_native.so` 的 ELF `LOAD` 段仅有 4 KiB 对齐。用同版锁定源码、Rust 1.95.0 和 NDK `28.2.13676358` 重新链接该库，目标为 `aarch64-linux-android24`，链接参数为 `-Wl,-z,max-page-size=16384` 和 `-Wl,-z,common-page-size=16384`。新库保留原有四个导出符号和 `libandroid.so` 动态依赖。本地 Gradle init 脚本将新库放进 ARM64 调试构建，沿用原构建的其余依赖。[Android 对齐检查](https://developer.android.com/guide/practices/page-sizes)

- 本地候选包为 `dist/morrow-0.1.9-test.58-android-arm64-debug-16k-candidate.apk`，SHA-256 为 `fdd4a57065f68e7db72ef899ebc97f1e17bb28ba1c107bc0846022504eca630f`。候选包通过 APK v2 签名、ZIP 对齐及全部 8 个原生库的 `LOAD` 和 GNU RELRO 静态检查。逐条比较 APK 内的文件时，只有 Irondash ARM64 库的内容发生变化。
- 原始调试包仍可用于基线对照。当时的候选包使用本机临时 Gradle 配置。12 月 12 日的 Rust 工作台构建已将相关对齐步骤纳入项目，验证结果见本文开头。

## test.58 接手检查（2026-12-05 至 12-06）

Android 接手分支 `codex/android-continuation` 以 Windows 测试预览提交 `fb901c5beeb2024ca0d0773667f943fe42e7c386` 为起点。这一提交要求 Flutter 3.50.0 和 Dart 3.14.0，Flutter 的 Android 默认配置为最低 API 24、编译与目标 API 36、NDK `28.2.13676358`。本机 SDK 已具备这些组件。公开 Android ARM64 APK 仍来自 [test.1 发布](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.1)。

| 检查 | 结果 |
| --- | --- |
| 发布提交 `fb901c5b` 的 ARM64 APK | 已恢复锁定的 Flutter 框架源码。对应 Dart SDK 二进制下载超时，发布提交尚未完成编译。 |
| 较早的 test.58 提交 `77246617` | 在独立检出使用 Flutter 3.44.0 / Dart 3.12.0，离线解析依赖，Android 布局及共享界面回归共 16 项通过。ARM64 Gradle 构建在 `default-arm64-v8a.jar` 下载阶段停滞，终止后保留日志，尚无 APK。 |
| 设备 | `adb devices -l` 无在线 Android 设备，这次没有安装或启动验证。 |
| Windows 对照 | [test.58 Windows x64 测试预览](https://github.com/StarrySky7D4/morrow/releases/tag/v0.1.9-test.58-windows-prebuild.1) 已发布，覆盖长输入、会话管理和卡片附件。完整 Windows P2/P3、SDK26、G04 和 SDK 冻结仍开放，SDK4700 的历史 ACK 仍为 `Unknown`。 |

Windows 上恢复构建环境时，先检查 Flutter 保存的 `jdk-dir`。本次常规 Flutter 构建使用了归档前留下的失效路径，即使调用方设置了 `JAVA_HOME` 也会失败。使用下文已有的 Gradle 入口和有效的进程级 `JAVA_HOME` 可以继续构建。`--offline` 只作用于 Gradle 的依赖解析，`media_kit_libs_android_video` 仍会从 [上游 v1.1.7 发布](https://github.com/media-kit/libmpv-android-video-build/releases/tag/v1.1.7) 下载媒体库，并检查缓存文件的摘要。

当前 Android 从 `lib/main.dart` 启动，卡库由 `SharedPreferences` 保存。Windows 的 Rust 宿主由 `lib/plugins/bootstrap_native.dart` 接入，Codex 卡片还依赖可写工作台、编辑器、插件包和受控 IO。追赶顺序沿用 [AND-01–06 路线](ANDROID_PLUGIN_RUNTIME.md)，先完成发布提交的 ARM64 构建和设备启动，再按 AND-01/02 验证 Android 随包 Rust 核心与唯一内容库，最后以 Windows 预览已验收的模型选择、长输入、流式回复、引用附件和会话恢复为功能对照。

### 预取 Android 媒体库

如果 Gradle 卡在 `default-arm64-v8a.jar` 的下载，先在项目根目录使用 PowerShell 7.4 或更新版本运行 `pwsh -File tool/prepare_android_media.ps1`，再重跑原构建命令。脚本通过已登录的 GitHub CLI 获取上游 v1.1.7 的四个 ABI 资产，校验 SHA-256 后写入 Gradle 使用的 `build/media_kit_libs_android_video/v1.1.7`。已有四个 JAR 时，可传入 `-SourceDirectory` 从本地补齐缓存。清理 `build` 目录后需重新准备缓存。适用的 Pub 版本固定为 `media_kit_libs_android_video` 1.3.8。[上游发布](https://github.com/media-kit/libmpv-android-video-build/releases/tag/v1.1.7)

test.58 的 Flutter 3.50.0 工具链要求 Gradle 9.3.1、Android Gradle Plugin 9.1.1 和 Kotlin Gradle Plugin 2.4.10 或更新版本。Android 工程使用上述版本并校验 Gradle 发行包的 SHA-256。[Gradle 官方校验值](https://gradle.org/release-checksums/#9.3.1)

## 历史构建记录与操作方法

2026-09-15 补充：本文保留旧 Android 构建与设备记录，不表示新 Rust 插件架构已经接入。新架构的隔离 Service、Cap’n Proto 传输、共享对象、后台恢复及 API 分级任务见 [Android 插件执行域方案](ANDROID_PLUGIN_RUNTIME.md)。实际最低系统版本须按构建配置和能力分别核对。

已添加 Android 工程及移动端文件适配。最低 Android 7.0（API 24），编译／目标 API 36，Flutter 3.44.0。ARM64 调试 APK 已完成构建与包内容检查，已在 Android 16 真机安装启动并连接 Flutter 调试器，完整功能验证尚未完成。

## 本机准备

安装 JDK 17，以及 Android SDK 的 Command-line Tools、Platform-Tools、Platform 36、Build-Tools 36.0.0、NDK 28.2.13676358。SDK Manager 提示的许可证需在本机阅读并接受。无需为构建安装模拟器。

官方说明：[Flutter Android 环境](https://docs.flutter.dev/platform-integration/android/setup)、[Android SDK 工具](https://developer.android.com/tools/sdkmanager)。

项目内安装入口（复用 `tool/vendor/java/` 中的 JDK；SDK 默认保存在 Git 忽略的 `tool/vendor/android-sdk/`）：

```powershell
pwsh -File tool/setup_android.ps1
# 官方下载无法直连时，使用本机可用的 HTTP 代理：
pwsh -File tool/setup_android.ps1 -Proxy http://127.0.0.1:10809
```

安装脚本校验官方 Command-line Tools 下载包的 SHA-256，安装上述 SDK/NDK 与 CMake 3.22.1；许可证由 SDK Manager 在终端显示并交互确认。安装成功后才保存 Flutter 的 SDK/JDK 路径。指定的代理仅用于 SDK 下载与 SDK Manager；Gradle/Maven 构建仍需要可用网络。

已有 SDK 时，可在当前 PowerShell 会话加载路径：

```powershell
. ./tool/enter_android.ps1 -AndroidSdk 'C:\你的AndroidSDK目录'
# 使用项目内默认 SDK 时：
. ./tool/enter_android.ps1
```

不设置系统级环境变量；新终端重新加载脚本即可使用 `java`、`adb`、`sdkmanager`。

```powershell
flutter doctor --android-licenses
flutter doctor -v
flutter pub get
flutter analyze
flutter test
pwsh -File tool/build_android.ps1 -AndroidSdk 'C:\Users\你的用户名\AppData\Local\Android\Sdk' -Jdk 'C:\你的JDK17目录'
```

脚本默认按 ABI 拆分，构建 ARM64 调试预览 APK，保存至 `dist/morrow-<版本>-android-arm64-debug.apk`，附 SHA-256。已设置环境变量时可省略路径；也会识别项目忽略目录 `tool/vendor/java/` 内的 JDK。用 `-Flutter` 指定锁定版本的 `flutter.bat`，用 `-OutputDirectory` 为候选包选择独立的输出目录。32 位手机用 `-Architecture android-arm`，x64 模拟器用 `-Architecture android-x64`。

也可直接运行 `flutter build apk --debug --target-platform android-arm64 --split-per-abi`，产物在 `build/app/outputs/flutter-apk/app-arm64-v8a-debug.apk`；连接设备后可用 `flutter run -d <设备ID>` 或 `adb install -r <APK路径>`。

## 按需使用 Maven 镜像

`tool/android_mirrors.init.gradle` 将 Google Maven、Maven Central 和 Gradle Plugin Portal 映射到阿里云对应仓库，同时保留其他自定义仓库。仅在本次 Gradle 命令显式指定时生效，不修改全局 Gradle 配置。仓库地址参考[阿里云官方说明](https://help.aliyun.com/zh/document_detail/436767.html)。

在项目根目录的 PowerShell 中执行以下 ARM64 调试构建：

```powershell
./tool/build_android.ps1 -GradleInitScript ./tool/android_mirrors.init.gradle
```

传入 `-GradleInitScript`、`-Offline` 或 `-DisableKotlinIncremental` 时，脚本先让 Flutter 更新插件配置及版本，再直接运行 Gradle，可用 `-Jdk` 为这次进程指定 JDK。Gradle init 脚本支持按执行顺序传入多个路径。源码与 Pub 缓存分盘且 Kotlin 增量编译报路径错误时，加入 `-DisableKotlinIncremental`。已经缓存 Dart 和 Maven 依赖时可用 `-Offline`，媒体库仍须按上文单独预取。

在 C 盘源码、D 盘缓存的工具链上，使用该入口离线重建了 ARM64 test.58 调试包，验证 APK v2 签名及版本码 `2062`。传入本机 Irondash init 脚本后，也可复现上文 16 KiB 候选包的 SHA-256。

## 签名

预览包使用本机调试签名，包名 `dev.starrysky7d4.daemon.preview`。正式包名为 `dev.starrysky7d4.daemon`，两者可并存，数据独立。预览包不用于正式分发；换电脑后调试签名可能变化。

正式构建需自己的长期签名密钥及 `android/key.properties`，例如：

```properties
storeFile=C:/private/daemon-release.jks
storePassword=你的存储密码
keyAlias=daemon
keyPassword=你的密钥密码
```

配置后运行脚本的 `-Release` 或 `flutter build apk --release`。未配置时明确停止，避免把调试签名当作正式签名。密码文件、JKS／keystore 已排除出 Git，密钥需自行备份，后续覆盖安装使用相同签名。

## 手机端行为与验证范围

- 复用单栏／平板布局；内容避开系统状态栏、导航栏和键盘，状态栏图标跟随深浅主题。手机不显示 Windows 窗体圆角控制。
- Android 的透明选项保留透明面板，以当前主题作为应用承载底色，不透出桌面或其他应用。
- 系统选择器导入文件；附件副本保存在应用私有目录。另存使用系统“创建文档”；外部打开使用只读、临时授权的 `content://` URI。无需申请全盘存储权限。卸载／清除应用数据会删除内部内容，重要附件请先另存。
- 歌词按外部文件、内置标签、联网搜索读取。Android 不保证能读取歌曲原目录的相邻文件，请同时选择歌曲与同名 `.lrc`，或手动导入歌词。歌词选择器显示所有文件，以兼容没有 LRC MIME 类型的文件管理器；选择后校验扩展名。
- Android 剪贴板文件取决于来源应用提供的格式；不可读取时用“导入文件”。CAD／Blender 作为附件保存，外部打开需要手机安装对应应用。
- 已声明联网权限；网络媒体优先使用 HTTPS。未添加后台播放服务、锁屏控制或音频焦点管理，这些不属于本轮准备内容。
- 原生文件选择、取消另存、CAD 外部打开、音视频解码、剪贴板 content URI、旋转与系统返回仍需在真实 Android 设备验证。组件测试不能代替这些验证。

本轮检查：`flutter analyze` 无问题，33 项单元／组件测试全部通过，包括新增 Android 系统边距、键盘与状态栏图标测试；PowerShell 构建脚本语法检查通过。

## 2026-09-09 已完成的环境配置

- Flutter 3.44.0、Dart 3.12.0、Microsoft OpenJDK 17.0.20.1；Flutter 已保存 Android Studio、Java 和 SDK 路径。
- SDK 位于 `C:\Users\<用户名>\AppData\Local\Android\sdk`。已补齐 Command-line Tools 22.0、Platform API 36（revision 2）以及插件需要的 API 31、34、35、Build-Tools 36.0.0、NDK 28.2.13676358、CMake 3.22.1；保留原有 API 37 与模拟器组件。
- 全部 SDK 许可证已接受，`flutter doctor -v` 返回 `No issues found!`，网络检查通过。
- Gradle 9.1.0 已下载，并通过 JDK 17 启动检查。
- 原生 Java Selector 在默认临时路径上出现 `Unable to establish loopback connection` / `UnixDomainSockets.connect0: Invalid argument`。指定项目内的 socket 临时目录后，最小 Selector 测试和 Gradle 启动均通过。构建脚本通过 `JAVA_TOOL_OPTIONS` 传递此设置，保留已有显式设置，并在退出时恢复原值；未修改系统设置。参数说明见 [Java Networking](https://docs.oracle.com/en/java/javase/17/core/java-networking.html)。
- 当前没有连接的 Android 真机或运行中的模拟器。环境检查不替代 APK 编译和设备运行验证。

```powershell
pwsh -File tool/build_android.ps1
```

## 2026-09-09 兼容性修复与 APK 验证

`android/cargokit_gradle9_compat.gradle` 由根 Android 构建脚本加载，仅为 `irondash_engine_context` 和 `super_native_extensions` 的 Gradle 9 构建提供 `project.exec` 到 `ExecOperations` 的兼容适配。旧 API 的移除说明见 [Gradle 9 升级文档](https://docs.gradle.org/current/userguide/upgrading_major_version_9.html)。插件更新为原生支持新 API 后可移除此适配层。

适配保留子进程工作目录、参数、环境和非零退出失败语义，从 `android/local.properties` 补齐 `FLUTTER_ROOT`，创建 Windows 启动脚本提前写入的 `.dart_tool` 目录，并在任务结束时检查所有所需原生库存在且非空。未修改 Pub 缓存中的插件源码。

- 阿里云 Maven 镜像已实际拉取 AGP、AndroidX 与 Kotlin 依赖；个别 AndroidX 文件使用华为云补拉，并与 Google 官方 SHA-1 核对。Flutter 调试引擎由 Google Storage 下载完成。
- Cargokit 的 GitHub 普通下载入口连接中断后，改用官方 Release Asset API 获取两个插件的 ARM64、x86、x64 预编译库及签名。六个库均通过插件内置公钥的 Ed25519 验证后才写入缓存。下载与校验材料保存在 Git 忽略目录 `build/android-env-check/native-download/`。
- 隔离 Gradle 检查通过：环境变量、工作目录、非零子进程退出传播、适配作用域，以及缺库时拒绝继续打包。日志为 `build/android-env-check/compat-smoke-exec.log` 和 `compat-smoke-missing.log`。
- ARM64 APK 构建成功：最后一次耗时 22 秒，292 个任务（33 执行，259 使用已有结果）。日志为 `build/android-env-check/compat-build.log`。
- APK：`dist/morrow-0.1.7-android-arm64-debug.apk`，107,005,987 字节。包名 `dev.starrysky7d4.daemon.preview`，版本名 `0.1.7-preview`，版本码 `2008`（基础版本码 8 加 Flutter 的 ARM64 拆分偏移），最低 API 24，目标 API 36。
- `apksigner verify --verbose` 验证通过，使用本机调试签名和 APK v2 签名。包中 8 个原生库全部验证为 ARM64 ELF，包含 Flutter、irondash、super_native_extensions、媒体和 Dart JNI 库。
- SHA-256：`14037ab0027521bf401a30062c7c989f705e2f39b1c3e588dcb56e1c70417d41`，同目录保存 `.apk.sha256` 文件。
- 最终 `flutter doctor -v` 的 Android 工具链通过、全部许可证已接受；网络检查仍报告 `https://maven.google.com/` 直连超时。上述镜像构建已成功。日志为 `build/android-env-check/flutter-doctor-final.log`。

2026-09-09 已在 vivo V2426A（Android 16、ARM64）成功安装并冷启动预览 APK，连接 Flutter attach 与 DevTools。已检查真机界面渲染及输入弹窗，捕获的应用日志未发现 Flutter 异常或致命崩溃；日志位于 `build/android-env-check/device-debug.log`。音视频、剪贴板与文件选择等完整设备功能仍待验证。正式签名构建仍需配置自己的长期密钥。

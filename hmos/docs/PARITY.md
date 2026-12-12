# 功能对齐与 Rust 复用检查

**v273 / dev262** 侧栏提示和页脚按 Flutter 的组件配置与主题绘制，默认不加框。编辑器保留反向选区。只读搜索复用 Rust 普通查询，切换权限会丢弃旧结果。卡片和任务复制限制在本机。Node 2,212 项与 Rust 326 项通过，Rust 另有 23 项忽略。模拟器已复核重启恢复选区及只读搜索。详见 [v273 验证](../reports/ui-source/v273/validation.md)。

**v272 / dev261** 已有卡片的待办、收藏和删除集中在详情页。旧 HMOS 草稿如有未添加的待办，可先添加并保留正文，再单独保存。API 26 独立模拟器从 dev.260 覆盖升级，验证原待办只添加一次，正文保存、冷启动及折叠屏勾选均通过。2,199 项 Node 测试和 326 项 Rust 测试通过，23 项 Rust 测试忽略。异常回执与输入法并发由受控用例覆盖，真机和整体验收仍待验证。[v272 验证](../reports/ui-source/v272/validation.md)

**v271 / dev260** 从实验切出后，粘贴目标随隐藏字段回到正文。六个工作台分区分别记住滚动位置，回收站支持按附件名搜索。快捷记录材质兼容 Windows 与旧 HMOS 标识，新拟态模式选项按选中状态绘制内凹和高光，筛选状态补齐玻璃图层。2,192 项 Node 测试和 326 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器验证粘贴、切页、冷启动后材质选择及折叠布局。混合数据迁移和附件名搜索由自动化测试覆盖，真机与全界面边线仍待核对。[v271 验证](../reports/ui-source/v271/validation.md)

**v270 / dev259** 模型连接和选择器支持窄屏换行、输入法候选保护及分项错误提示。切换接口时地址同步更新。实际读取唯一引用后才允许审阅原卡修改，长回答可通过内置插件原文引用进入草稿。2,179 项 Node 测试和 326 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器使用回环服务验证模型查询重试、读卡、限流、9,018 字符草稿、冷启动和德语折叠屏布局。真实模型、ARM64 真机和签名发布待验证。[v270 验证](../reports/ui-source/v270/validation.md)

**v269 / dev258** 助手回答保存失败时可在当前资料库内重试保存，不会再次请求模型。会话标题支持两行，长文编辑和消息操作跟随 Flutter 布局，Markdown 短表按宽度等分。2,159 项 Node 测试和 326 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器验证升级后草稿与引用恢复、德语和西班牙语标题、长问题、中断消息和双栏预览。保存失败通过受控测试验证，在线推理、ARM64 真机和签名发布待验证。[v269 验证](../reports/ui-source/v269/validation.md)

**v268 / dev257** 未启用助手时也可查看本地会话、编辑问题并引用卡片。详情关闭后丢弃迟到的编辑请求，纸张纹理采用 Flutter 的网点分布。2,135 项 Node 测试和 326 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器验证两种启用状态下的升级、折叠屏与冷启动恢复，并抽样核对深浅主题的网点。在线推理、ARM64 真机与签名发布待验证。[v268 验证](../reports/ui-source/v268/validation.md)

**v267 / dev256** 宽屏正文粘贴可自动打开双栏预览并保留输入焦点。外观设置补齐色调端点、画布和保存状态的本地化。概览与收藏菜单转为项目后提供“查看”。最终 2,123 项 Node 测试、326 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器验证升级、选区替换、折叠屏预览、项目跳转和冷启动。该模拟器上 Shift+Insert 未读到剪贴板内容，保留选区后可直接按 Ctrl+V。ARM64 真机及签名发布待验证。[v267 验证](../reports/ui-source/v267/validation.md)

**v266 / dev255** 普通关闭编辑器时静默保留新卡草稿，明确点击“保留草稿”后才提示写入成功。修正俄语、韩语玻璃模式标签断词。收件箱转为项目后可点击“查看”进入项目列表。2,113 项 Node 回归、326 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器验证升级、冷启动、草稿恢复、语言与玻璃模式切换、项目移动和查看。只查看已有卡片时沿用不新建草稿的约定。ARM64 真机与签名产品待验证。[v266 验证](../reports/ui-source/v266/validation.md)

**v265 / dev254** 修正侧栏外观标题断词、折叠屏中文主标题断行和德语空项目操作截断。新建入口可恢复键盘焦点，紧凑 Codex 页保留未确认操作的手动核对入口。2,100 项 Node 回归与 326 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器验证九种语言的侧栏标题、设置页、项目操作、键盘与冷启动。待跟进部分玻璃材质选项断词及空编辑器退出提示。ARM64 真机和签名发布待验证。[v265 验证](../reports/ui-source/v265/validation.md)

**v264 / dev253** 新建卡片持久化创建时间，概览与详情按语言显示。调整首页插画和记录入口、收藏切换、项目计数换行及详情固定提示与原请求核对。2,089 项 Node 回归和 326 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器复测覆盖升级、折叠、收藏、冷启动及中德文显示。德语外观栏标题断词、ARM64 真机与签名发布尚待跟进。[v264 验证](../reports/ui-source/v264/validation.md)

**v263 / dev252** 纯色预设可随主题切换明暗，Windows 导入保留预设编号，旧自定义色值继续生效。玻璃示例、排序及阶段提示和筛选渐变对齐 Flutter。修复新建卡片保存成功后仍被旧搜索和筛选隐藏的问题。2,069 项 Node 回归和 322 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器复现旧版两项问题，复测新建、展开和折叠切换配色、冷启动与自定义色值。ARM64 真机和签名发布待验证。[v263 验证](../reports/ui-source/v263/validation.md)

**v262 / dev251** 新增图片和 GIF 插入正文，保存时把 Windows 草稿中能唯一识别的旧图片引用转换为附件 ID。修复自动保存时预览高度变化导致待办输入框滚出视口的问题，补齐预览重试、待办提示和主题样式。2,054 项 Node 回归、321 项 Rust 测试通过，23 项 Rust 测试忽略。API 26 独立模拟器验证 PNG 插入、宽窄屏预览、草稿恢复、保存卡片和重启后打开大图。整包迁移、ARM64 真机和签名发布待验证。[v262 验证](../reports/ui-source/v262/validation.md)

**v261 / dev250** 草稿历史刷新和翻页保留详情，窄屏可直接刷新。归档结果未确认时可按原操作号核对，防止重复提交。修复粘贴图片误改同前缀链接，补齐编辑器和附件悬停提示，PDF 增加系统预览入口。2,025 项回归通过。API 26 独立模拟器复现旧版问题，验证宽窄屏刷新、归档、冷启动和悬停提示。ARM64 真机和签名发布未验证。[v261 验证](../reports/ui-source/v261/validation.md)

**v260 / dev249** 侧栏提示、底部提示与小事清单共用编辑器。新增后自动滚动和聚焦，长按支持预览、插入线与边缘滚动，超长时在保存前给出提示。补齐工作台和会话助手悬停提示，宽屏硬键盘模式下新会话获得输入焦点。1,853 项回归通过。API 26 独立模拟器验证宽窄屏排序、文字保存、重启后保留勾选状态及新会话焦点。ARM64 真机和签名发布未验证。[v260 验证](../reports/ui-source/v260/validation.md)

**v259 / dev248** 随身听支持点击曲目序号与标题播放、带图标的曲目菜单和连续拖动定位，复用既有 Rust 播放策略。歌词匹配反馈和重试按曲目区分，补齐九语文案。1,829 项回归通过。API 26 独立模拟器验证升级保留曲单、长按与右键菜单、拖动定位、本地 LRC 导入和页脚跟随切歌。在线匹配使用受控测试，ARM64 真机和签名发布未验证。[v259 验证](../reports/ui-source/v259/validation.md)

**v258 / dev247** 编辑器增加九语粘贴说明、逐项导入进度及独立结果提示。工具区滚出时，页脚继续显示粘贴结果。沿用版本化草稿的 64 MiB 暂存预算。Codex 先列附件再读长正文，引用显示当前标题并禁用已删除卡片的打开操作，归档会话使用图标按钮。1,532 项回归通过。API 26 独立模拟器验证宽窄屏滚动、按钮及快捷键粘贴、超限提示与正常导入。原模拟器因空间不足保留首轮包。ARM64 真机和签名发布未验证。[v258 验证](../reports/ui-source/v258/validation.md)

**v257 / dev246** 对照 Flutter 调整附件行、媒体播放和图片缩放控件，补齐九语提示，统一按钮状态和执行时的来源检查。折叠屏上，迁移项目的编辑器文件名栏从 214 px 增至 598 px。模拟器验证草稿附件跨版本保留、图片缩放、音频全屏往返及另存内容一致。1368 项回归通过。更新设备检查工具后另跑 136 项附件测试。ARM64 真机和签名发布未验证。[v257 验证](../reports/ui-source/v257/validation.md)

**v256 / dev245** 工作台卡片与组件菜单按 Flutter 源码调整图标和操作顺序，长标题可换行。修复空结果无法切换排序、手动调整影响其他页排序的问题，更新收藏卡片和 Markdown 预览排版。1097 项回归通过。已在 x86_64 模拟器复测展开和折叠布局、右键、键盘、跨页排序及迁移项目详情。原生库沿用 dev244，ARM64 真机和签名发布未验证。[v256 验证](../reports/ui-source/v256/validation.md)

**v255 / dev244** 按 Flutter 源码补齐「此刻的小事」的图标、动效与写入检查，统一已保存待办的整行右键、Shift+F10、菜单键和「更多」操作，修复撤销删除过期后仍可见及关闭菜单时一并退出详情的问题。981 项回归通过。模拟器复测详情、编辑器、小事持久化及回收站过期状态。沿用 dev243 的两份原生库，ARM64 真机与签名发布未验证。[v255 验证](../reports/ui-source/v255/validation.md)

**v254 / dev243** 按 Flutter 源码调整草稿列表和只读预览，分开检查保存结果与重试原请求。三折叠模拟器验证宽窄屏首屏、固定底栏、Markdown 预览和恢复编辑，隔离诊断包验证丢失回复与请求未送达。Rust 测试 315 项通过、23 项忽略，另有 828 项回归通过。ARM64 真机与签名发布未验证。[v254 验证](../reports/ui-source/v254/validation.md)

**v253 / dev242** 按 Flutter 源码调整工作台列表、卡片和音乐面板动效、详情标题与底部操作。修复卡片的可点击区域延伸到页脚下方的问题。三折叠模拟器上，同一张卡片的正文可见高度从 1136 px 增至 1274 px，折叠后可滚动读完 60 字符标题。612 项回归通过，ARM64 真机与签名发布未验证。[v253 验证](../reports/ui-source/v253/validation.md)

**v252 / dev241** 「插件与服务」新增内置工作台插件，支持刷新、启停和文字工具。停用后仍能查看卡片、保存独立草稿和选择排序。Rust 库测试 312 项通过、23 项忽略，界面及业务回归 573 项通过。三折叠模拟器已验证文字转换、停用后冷启动和恢复编辑。ARM64 真机与签名发布未验证。[v252 验证](../reports/ui-source/v252/validation.md)

**v251 / dev240** 按 Flutter 恢复「插件与服务」独立卡片、网络入口、内容保护分组和 Codex 对话页头。网络与文件访问页的九组卡片可分别设置材质。模拟器已验证权限卡片保存、冷启动读回和重置，481 项回归通过。Windows 内置工作台插件管理仍有差距。[v251 验证](../reports/ui-source/v251/validation.md)

**v250 / dev239** 按 Flutter 源码将 Codex 入口移至「空间外观」。折叠屏搜索框从 148 px 加宽至 292 px。修复退出设置时快速记录框抢焦点、误唤起输入法的问题。已验证对话与原卡片之间的往返。Windows test.58 能读回四张测试卡片，尚不能直接恢复鸿蒙整库备份。[v250 验证](../reports/ui-source/v250/validation.md) · [Windows 读回](../reports/ui-source/v250/windows-readback.md)

**v249 / dev238** 修复折叠屏卡片详情标题末字母单独换行和操作区占三行的问题。实测正文可滚动高度由 934 增至 1136 像素。详情和编辑器读到相同的迁移待办 ID 与状态。[v249 验证](../reports/ui-source/v249/validation.md)

**v248 / dev237** Windows 旧卡迁移到格式 2 后可逐条确认同名待办。新卡写入 Flutter 默认颜色，收藏菜单显示标题，详情保留空正文。模拟器验证了导入、冷启动和折叠后切换状态，窄屏详情标题仍有孤字换行。[v248 验证](../reports/ui-source/v248/validation.md)

**v247 / dev236** 修复透明页脚与卡片标签重叠。展开和折叠时已复测首屏、滚动尾距和快捷记录位置。软键盘发送操作待复测。[v247 验证](../reports/ui-source/v247/validation.md)

**v246 / dev235** 概览和详情读取原卡片图标，概览按卡片颜色绘制标签，横幅适应文案高度。重新打开插件管理可恢复观察范围、核对并取消等待。展开和折叠实测发现窄屏页脚与卡片分类重叠。[v246 验证](../reports/ui-source/v246/validation.md)

**v245 / dev234** 在插件管理中加入「停止读取」，保留已确认游标供续读。Rust 已验证停止与 ACK 提交的边界，宽屏已回归直接读取和等待认领，双 ABI HAP 已构建。[v245 验证](../reports/ui-source/v245/validation.md)

**v244 / dev233** 接入「等待下一页变更并运行一次」。宽屏已验证切回同一资料库编辑后读取一页并推进游标，取消后新变更保持待读。双 ABI HAP 已构建，窄屏隔离包安装受设备存储空间阻塞。[v244 验证](../reports/ui-source/v244/validation.md)

**v243 / dev232** 接入逐页确认、原版 Windows 元数据插件执行、ACK 回执及书签续读。宽屏模拟器使用同一卡片的两次保存记录验证了取消、分两页读取和重启后核对游标。双 ABI HAP 已构建，窄屏 dev232 安装受模拟器存储空间阻塞。[v243 验证](../reports/ui-source/v243/validation.md)

**v242 / dev231** 将 Windows 的卡片变更观察接入鸿蒙插件管理。用户复核插件版本和卡片 ID 后，可在一小时内查看待读状态与已确认游标。双 ABI HAP 已构建，设备交互待验。[v242 验证](../reports/ui-source/v242/validation.md)

**v241 / Rust 核心** 复用 Windows 卡片变更元数据、ACK 回执和检查点。鸿蒙可以在同一资料库核对原游标与所选卡片的待读状态，插件宿主和观察面板待接入。[v241 验证](../reports/ui-source/v241/validation.md)

**v240 / dev230** 将 Windows 工作台的键鼠输入延伸到鸿蒙卡片编辑、实验字段与待办。宽屏编辑器和待办表单提供软键盘入口，窄屏继续使用系统输入法。[v240 验证](../reports/ui-source/v240/validation.md)

**v239 / dev229** 对齐 Windows 工作台的键鼠搜索和快捷记录。宽屏点击输入时保留工作台焦点，软键盘可从搜索框旁启用。宽屏已验证 `Ctrl+K`、回车保存和冷启动读回，窄屏已验证触屏唤起软键盘。[v239 验证](../reports/ui-source/v239/validation.md)

**v238 / dev228** 对齐文件和目录读取的原任务核对与归档。任务编号及 Rust 校验回执按资料库保存，重启可读回。宽屏文件和窄屏目录已验证读回及归档，另实测中断后保留原编号和未知结果。[v238 验证](../reports/ui-source/v238/validation.md)

**v237 / dev227** 补齐宽屏 Codex 的键鼠输入、可选软键盘和侧栏关闭后的焦点返回。完成长文后可以直接发送。宽窄屏回环复测面板关闭期间读取引用和生成回复，并验证冷启动读回。[v237 验证](../reports/ui-source/v237/validation.md)

**v236 / dev226** 对齐 Flutter 的工作台会话生命周期。用户关闭 Codex 面板后，已确认的请求可在前台继续，回复归档到原会话。窄屏回环实测关闭期间读取引用、重开后显示回复以及冷启动读回。[v236 验证](../reports/ui-source/v236/validation.md)

**v235 / dev225** 对齐 Codex 引用卡片操作。宽窄屏关闭引用详情后返回原会话。发送确认显示所选卡片的当前版本，窄屏回环实测改名后的卡片、原附件和重启读回。[v235 验证](../reports/ui-source/v235/validation.md)

**v234 / dev224** 对齐 Flutter 的保存后反馈。正常保存与收藏直接更新工作台，卡片标题可以立即点开。删除撤销保留原来的时间窗口，其他卡片的成功操作不会抢占提示。[v234 验证](../reports/ui-source/v234/validation.md)

**v233 / dev223** 对齐 Flutter 连续打开卡片附件的操作。鸿蒙按文件保留经校验的只读副本，结束查看后可逐份清理。宽窄屏模拟器验证两份附件可先后打开并独立清理。[v233 验证](../reports/ui-source/v233/validation.md)

**v232 / dev222** 对齐 Flutter 的 Markdown 图片交互。正文和表格中每个远程图片位置独立等待点选，失败提示带原说明，长标签按单元格宽度换行。宽窄屏复测实际 HTTP 响应和画面。[v232 验证](../reports/ui-source/v232/validation.md)

**v231 / dev221** 对齐 Flutter 的 Codex 长回复排版与滚动跟随。宽窄屏均验证长回答末尾的表格及代码、翻阅旧消息时保持位置，以及回到末尾附近后继续跟随。 [v231 验证](../reports/ui-source/v231/validation.md)

**v230 / dev220** 对齐 Flutter 工作台筛选的结果核对、终止重试和历史容量提示。鸿蒙复用 Rust 卡片快照和读取台账保存请求与筛选结果。窄屏模拟器复测两种重试，宽窄屏常规包均复测筛选。 [v230 验证](../reports/ui-source/v230/validation.md)

**v229 / dev219** 对齐 Flutter 工作台切换分区时的 180 ms 淡入。就绪和等待视图共用同一进度，快速切换以最新分区为准。宽窄屏复测返回原卡片位置。 [v229 验证](../reports/ui-source/v229/validation.md)

**v228 / dev218** 修复工作台宽屏瀑布流末尾的留白。可滚动区域直接承载懒加载瀑布流，快捷记录沿用 Flutter 的 22 vp 顶部间距。宽窄屏隔离包均复测滚动末尾，标准双 ABI 包复用 dev217 原生库。 [v228 验证](../reports/ui-source/v228/validation.md)

2026-12-11 **v227 / dev217** 将新版 Rust 文件变更台账和工作台浮动页脚纳入同一份标准双 ABI 包。两个 x86_64 隔离测试库从 SQLite v21 升级到 v23，逐条核对原记录与事件位置，窄屏复测原卡读回，宽屏复测外观栏收放后的页脚位置。 [v227 验证](../reports/ui-source/v227/validation.md)

2026-12-11 **v226** 对照 Flutter 将提示和歌词浮在工作台底部。卡片从页脚后方滚过，快捷记录在滚动末尾预留 94 vp。窄屏软键盘弹出时收起页脚，给输入框和发送按钮留出操作空间。 [v226 验证](../reports/ui-source/v226/validation.md)

2026-12-11 **v225** 复用 Windows 文件任务的 Rust 台账。新建、替换、删除和重命名使用专用事务绑定原计划和执行结果。新建与替换额外保留原始字节和可签名回执。鸿蒙共享目录的实际执行待接入。 [v225 验证](../reports/ui-source/v225/validation.md)

2026-12-11 **v224 / dev214** 设置子页按 Flutter 曲线在共享画布交叉淡入淡出，侧栏与卡片直达入口采用相同转场。宽屏慢速包核对双向中间帧，常速包复测回到原卡片菜单焦点。 [v224 验证](../reports/ui-source/v224/validation.md)

2026-12-11 **v223 / dev213** 对照 Flutter 的设置子页路由，按原入口逐层返回并保留父页滚动位置和焦点。宽窄屏复测字体与材质编辑的返回，宽屏另验证侧栏直开的字体页回到原工作台。 [v223 验证](../reports/ui-source/v223/validation.md)

2026-12-11 **v222 / dev212** 对照 Flutter 保留工作台与已打开的设置页。宽窄屏复测卡片原位、滚动容器复用和焦点交接。宽屏另验证低内存时释放离屏设置。 [v222 验证](../reports/ui-source/v222/validation.md)

2026-12-11 **v221 / dev211** 对照 Flutter 的设置切换，让动画中的可见页继续提供操作，至换页中点再交接焦点。窄屏返回「显示外观设置」，宽屏返回「展开完整设置」。 [v221 验证](../reports/ui-source/v221/validation.md)

2026-12-11 **v220 / dev210** 对照 Flutter 的查询等待态，在同一滚动区显示横向等待指示并隐藏卡片布局。双模拟器确认等待时旧卡片不可操作，同页结果返回后复用原位卡片并保持坐标。 [v220 验证](../reports/ui-source/v220/validation.md)

2026-12-11 **v219 / dev209** 对照 Flutter 恢复工作台同页查询前的滚动位置。宽窄屏均验证查询、清空无结果的搜索和退出设置后回到原卡片位置。宽屏另验证切换分区再返回。 [v219 验证](../reports/ui-source/v219/validation.md)

2026-12-11 **v218 / dev208** 字体设置按 Flutter 统一主题输入框、操作区和预览。系统菜单读取设备字体家族，选择先预览，应用后沿用 Rust 偏好回执。两端验证系统字体应用与重启读回，窄屏复测 TTF 导入。[v218 验证](../reports/ui-source/v218/validation.md)

2026-12-11 **v217 / dev207** 材质来源和语言选择接入共用的主题输入框。材质循环候选可见并说明禁用原因，长列表按需创建条目。宽屏复测了禁用、滚动和键盘选择，窄屏复测了语言偏好读回。 [v217 验证](../reports/ui-source/v217/validation.md)

2026-12-11 **v216 / dev206** 对照 Flutter 共用开关，设置与随身听六处应用统一的 52 × 32 vp 轨道。新拟态使用凹槽，工业风与粗野主义使用滑块图标。双模拟器对照外观并分别复测拖动和键盘切换。 [v216 验证](../reports/ui-source/v216/validation.md)

2026-12-11 **v215 / dev205** 组件材质列表和编辑区沿用 Flutter 的玻璃面板规则，恢复超透底色、液体光边和列表返回位置。补齐工作台侧栏选中项的凹陷及选中语义。两台模拟器复测列表和返回，宽屏核对键盘与侧栏像素。[v215 验证](../reports/ui-source/v215/validation.md)

2026-12-11 **v214 / dev204** 在卡片和草稿中读取 XLSX。复用 Rust 的附件校验与 Office 包解析，支持切换工作表、保留合并单元格、按地址跳转和复制区域。宽窄屏验证剪贴板读回及原件字节一致的另存。[v214 验证](../reports/ui-source/v214/validation.md)

2026-12-11 **v213 / dev203** 对照 Flutter 的外观选择器，复现七种风格的图标和样片。风格、玻璃材质、色调和画布选项按选中状态绘制浮起或凹陷，宽窄屏核对上沿像素、键盘选择和偏好读回。[v213 验证](../reports/ui-source/v213/validation.md)

2026-12-11 **v212 / dev202** 在卡片与草稿内阅读 DOCX。复用 Rust 的 Office 包读取、附件校验和工作台富文本阅读组件，保留标题、列表、表格及本地嵌入图片。两端验证翻页、复制和字节一致的原件另存。[v212 验证](../reports/ui-source/v212/validation.md)

2026-12-11 **v211 / dev201** 接入扫描 PDF 的本机文字识别。支持逐页识别和复制，并可在查找中识别无文字层页面。两台模拟器验证页图回退，模拟回包验证扫描页与文字层合并命中。真机 OCR 待验。[v211 验证](../reports/ui-source/v211/validation.md)

2026-12-11 **v210 / dev200** 在应用内 PDF 阅读器中加入跨页文字查找、结果跳转和页面文字复制。搜索沿用 Rust 文字层提取和原件摘要校验，界面按 UTF-16 偏移显示命中。[v210 验证](../reports/ui-source/v210/validation.md)

2026-12-11 **v209 / dev199** 草稿和卡片详情接入本地 PDF 阅读。按原卡片修订或草稿附件读取校验副本，复用 Rust PDF 页渲染和现有图片缩放。查看、调用默认应用和导出均使用原附件身份。[v209 验证](../reports/ui-source/v209/validation.md)

2026-12-11 **v208 / dev198** 对照 Flutter 的 `errorText`，新建和编辑卡片共用标题必填提示、错误描边与计数行。焦点回到当前草稿的标题，修正后继续使用原 Rust 草稿和卡片保存流程。[v208 验证](../reports/ui-source/v208/validation.md)

2026-12-11 **v207 / dev197** 已保存卡片编辑器复用参照 Flutter 待办表单的详情输入组件。两个入口共用浮动标签、主题边线、光标和选区样式。编辑器沿用原生选区、草稿归属、输入规则和 Rust TaskId 提交路径。[v207 验证](../reports/ui-source/v207/validation.md)

2026-12-11 **v206 / dev196** 已保存待办行随当前 TaskId 顺序连接正反向 Tab。详情和编辑器均可从待办行进入新增框，之后按可用状态经过添加、阶段及保存操作。窄屏和宽屏以同名 TaskId 复测。[v206 验证](../reports/ui-source/v206/validation.md)

2026-12-11 **v205 / dev195** 按 Flutter 的 `VersionedTaskPanel` 对齐移除和批量完成确认框，九种语言显示对应的任务内容及目标阶段。鸿蒙详情和编辑器共用确认层，保留 Tab、回车和取消后的焦点返回。退出动画完成后复核原卡修订与 TaskId，再走 Rust 提交。[v205 验证](../reports/ui-source/v205/validation.md)

2026-12-11 **v204 / dev194** 对照 Flutter 的 `VersionedTaskPanel`，卡片详情使用 54 vp 的主题待办输入框和浮动标签。未提交阶段随详情和分类切换重置，在同分类新增待办后保留。三项进度、阶段写入及批量完成沿用原 Rust 卡片修订与 TaskId 回执。[v204 验证](../reports/ui-source/v204/validation.md)

2026-12-10 **v203 / dev193** 正文采用与 Flutter 输入主题对应的填充、圆角和焦点颜色，复用鸿蒙的 `StyledInputFrame`。适配正文横向 18 vp、纵向 15 vp 的有效内距。双模拟器验证焦点、选区接续、计数和预览布局。[v203 验证](../reports/ui-source/v203/validation.md)

2026-12-10 **v202 / dev192** 对照 Flutter 的选区锚点，鸿蒙卡片文本和新卡待办在文档首尾选择后可继续缩小或扩大选区。横向选择复用 Rust 的 Unicode 16 字素划分与 NDK 词边界，纵向和行首尾延伸沿用 ArkUI 排版。[v202 验证](../reports/ui-source/v202/validation.md)

2026-12-10 **v201 / dev191** 对照 Windows 已存草稿退役，鸿蒙在只读审阅页增加确认入口，复用 Rust 原草稿世代校验、附件释放及历史记录。回执未知时按原操作查历史并核验附件暂存状态。宽屏模拟器验证活动草稿满额后退役及名额复用。[v201 验证](../reports/ui-source/v201/validation.md)

2026-12-10 **v200 / dev190** 对照 Flutter 编辑器的 96 vp 状态区，输入检查、回执和恢复信息使用独立滚动区域，底部操作固定在状态区下方。两种模拟器尺寸验证长回执下的保存与重启读回。[v200 验证](../reports/ui-source/v200/validation.md)

2026-12-10 **v199 / dev189** 对照 Flutter 的实验详情和 `SelectableText`，鸿蒙按语言显示空值，两组标签紧贴相应正文。原生选区沿用编辑器的纯文本剪贴板写入，读取卡片与草稿继续复用原 Rust 接口。双模拟器核对单行和多行回粘。[v199 验证](../reports/ui-source/v199/validation.md)

2026-12-10 **v198 / dev188** 对照 Flutter 编辑器的 `Wrap` 排列粘贴和导入按钮，行内与换行间距均为 12 vp。预览内容使用正文面板的内边距，宽屏分栏和窄屏预览切换沿用原生编辑控件及 Rust 草稿流程。[v198 验证](../reports/ui-source/v198/validation.md)

2026-12-10 **v197 / dev187** 对照 Flutter `collectionHeader` 的两层换行布局，工作台标题与筛选组分列两侧，筛选组按可用宽度换行。选中态使用全局材质的 `−0.8` 深度。双模拟器核对中俄文布局及扁平、新拟态下的筛选结果数。[v197 验证](../reports/ui-source/v197/validation.md)

2026-12-10 **v196 / dev186** 粘贴在正文检查前确认待保存的原始输入，避免同一选区的自动保存推进草稿世代而中止操作。确认后重新核对选区、输入和剪贴板，沿用原 Rust 事务写入。宽窄模拟器各验证六种粘贴间隔及重启读回。[v196 验证](../reports/ui-source/v196/validation.md)

2026-12-10 **v195 / dev185** 对照 Flutter 的普通文本输入框，鸿蒙卡片编辑器复制或剪切时只写入选中的纯文本。剪切沿用原生选区删除和撤销栈。双模拟器核对回粘、撤销重做以及重启后的正文和选区。[v195 验证](../reports/ui-source/v195/validation.md)

2026-12-10 **v194 / dev184** 对照 Flutter 附件按钮和预览弹窗的操作路径，鸿蒙在关闭预览并恢复来源面板后，把键盘焦点交回原附件按钮。关闭时仍在读取附件，等原操作释放资源后再恢复焦点。[v194 验证](../reports/ui-source/v194/validation.md)

2026-12-10 **v193 / dev183** 对照 Flutter 的页脚翻译，鸿蒙在显示层应用歌词状态和切换按钮的界面语言。窄屏补测使用本机根目录完成六文件多选，重启后核对三首曲目及有效歌词。[v193 验证](../reports/ui-source/v193/validation.md)

2026-12-10 **v192 / dev182** 对照 Windows 批量导入，自动匹配可忽略空白和超出曲库容量的同名 LRC。有效 LRC 继续按不区分大小写的主文件名匹配，随曲目写入 Rust 曲库。[v192 验证](../reports/ui-source/v192/validation.md)

2026-12-10 **v191 / dev181** 对照 Flutter 的可选歌词正文，鸿蒙在歌词获得焦点后支持 `Ctrl+A`、`Ctrl+C` 和本机剪贴板。歌名和歌手搜索框复用编辑器使用的主题边线。[v191 验证](../reports/ui-source/v191/validation.md)

2026-12-10 **v190 / dev180** 工作台纹理的 GIF 帧和视频播放状态驱动全局画布与弹窗的液体玻璃折射。暂停后保留最后画面的折射。双模拟器采样复查，宽屏对照确认弹窗的淡出内圈、外侧和中央像素一致。[v190 验证](../reports/ui-source/v190/validation.md)

2026-12-10 **v189 / dev179** 将 Flutter 共用弹窗的静态背景折射扩展到草稿及恢复、待办改名、窗口内附件预览、导入决定、歌词、纹理链接和色彩罗盘。叠层弹窗读取实际下方的面板，双模拟器核对改名弹窗边缘和 Esc 焦点返回。[v189 验证](../reports/ui-source/v189/validation.md)

2026-12-10 **v188 / dev178** 液体玻璃折射覆盖卡片详情与编辑器的静态工作台背景。按弹窗实际尺寸采样，保留原模糊、遮罩和交互。动态背景及其余弹窗的折射待实现。[v188 验证](../reports/ui-source/v188/validation.md)

2026-12-10 **v187 / dev177** 全局液体画布使用 ArkGraphics2D 在原模糊前重采样应用自己的静态背景。圆角边缘按 Flutter 的距离、法线和光源计算，中央继续显示原图层。双模拟器验证正式绘制组件的条纹位移。[v187 验证](../reports/ui-source/v187/validation.md)

2026-12-10 **v186 / dev176** 将 Flutter 玻璃材质的逻辑像素 σ 换算为 ArkUI 所需的物理半径，覆盖共用玻璃、组件材质预览与非透明液体画布。两种模拟器密度下，5、12、22 与 40 vp 模糊样本均缩小了和 Flutter 参考图的差距。[v186 验证](../reports/ui-source/v186/validation.md)

2026-12-10 **v185 / dev175** 对照 Flutter 编辑器快捷键，卡片文本和新卡待办的 `Ctrl+Shift+Home/End` 保留选区锚点。关闭 Num Lock 后，小键盘 7/1 可执行相同选择。输入和草稿同步继续使用现有 Rust 事务。[v185 验证](../reports/ui-source/v185/validation.md)

2026-12-10 **v184 / dev174** 按 Flutter 的阴影绘制顺序，在原圆角轮廓外绘制位移后的形状，使用 6 vp 裁剪边界。对照原 Flutter 绘制器生成的参考图，工业风、粗野主义和黏土样例的边缘像素误差降低。[v184 验证](../reports/ui-source/v184/validation.md)

2026-12-10 **v183 / dev173** 对照 Flutter 剪贴板 HTML 导入，Rust 按 `CF_HTML` 字节偏移或普通 HTML 的片段注释转换选区，保留表格和列表结构。模拟器已验证原件保存、重启读回和逐字节导出。[v183 验证](../reports/ui-source/v183/validation.md)

2026-12-10 **v182 / dev172** 对照 Flutter 待办面板，改名使用主题化的独立对话框，添加按钮位于输入下方。卡片编辑器支持按 Enter 添加待办，继续使用原 TaskId 事务和草稿接续。[v182 验证](../reports/ui-source/v182/validation.md)

2026-12-10 **v181 / dev171** 待办提交后的编辑器接续使用原 TaskId 回执。Rust 从提交记录核对任务修改的前后卡片来源，把已保留的输入写入同一草稿的新一代。较晚的卡片修订继续触发原草稿校验。[v181 验证](../reports/ui-source/v181/validation.md)

2026-12-10 **v180 / dev170** 对照 Flutter 待办行，在详情与编辑器显示直接操作和跟随主题的复选框，改名时聚焦当前任务的输入。既有任务菜单、明确决策和修订检查继续由原待办流程处理，保存沿用 Rust TaskId 事务。[v180 验证](../reports/ui-source/v180/validation.md)

2026-12-10 **v179 / dev169** 共用 Markdown 视图按 Flutter 的 28 vp 列表层级和 8 vp 块间距布局，窄列按阅读宽度收紧深层缩进。段落、列表编号、待办状态和引用边界继续由原 Rust 投影提供。[v179 验证](../reports/ui-source/v179/validation.md)

2026-12-09 **v178 / dev168** 对照 Flutter 的富文本粘贴，转换卡片正文时保留原始 HTML 附件。鸿蒙识别 ArkUI 选区导出的独立多行代码段，复用 Rust 代码块转换并保留换行、缩进和空行。[v178 验证](../reports/ui-source/v178/validation.md)

2026-12-04 **v177 / dev167** 对照 Flutter Markdown 的引用容器，在现有 Rust 渲染结果中保留引用边界。ArkUI 按原始分组绘制外层和内层引用，相邻独立引用分开显示。编辑器和详情沿用同一渲染与文本选区组件。[v177 验证](../reports/ui-source/v177/validation.md)

2026-12-04 **v176 / dev166** 对照 Flutter 工作台菜单，鸿蒙补齐菜单打开时的初始焦点。排序和阶段优先聚焦已选项，其余菜单聚焦首个可用条目。方向键和确认操作由 ArkUI 原生菜单处理，调用现有查询和 Rust 卡片更新。[v176 验证](../reports/ui-source/v176/validation.md)

2026-12-04 **v175 / dev165** 对照 Flutter 的主题焦点与输入框样式，工作台和弹窗接入当前主题强调色。编辑器复用输入框外层的焦点边线，工作台恢复菜单复用焦点返回流程。两个架构沿用 v174 的 Rust 静态库。[v175 验证](../reports/ui-source/v175/validation.md)

2026-12-04 **v174 / dev164** 按 Flutter 外观页布置风格选项、主题插件和选中状态。玻璃、主题色调与画布使用原生键盘按钮，主题接管材质期间按当前主题显示可用控件。沿用外观确认流程及 Rust 主题包校验。[v174 验证](../reports/ui-source/v174/validation.md)

2026-12-04 **v173 / dev163** 对照 Flutter 编辑器，将聚焦字段的 `Ctrl+V` 接到现有剪贴板流程。沿用鸿蒙系统授权和 Rust 附件校验、草稿确认。编辑目标或剪贴板变化时终止旧操作。[v173 验证](../reports/ui-source/v173/validation.md)

2026-12-04 **v172 / dev162** 对齐 Flutter 剪贴板文件逐项读取，保留同内容不同文件名的附件及顺序。单个原文件读取失败时继续读取其余记录。沿用系统粘贴授权、粘贴目标校验与 Rust 草稿附件回执。[v172 验证](../reports/ui-source/v172/validation.md)

2026-12-04 **v171 / dev161** 对齐 Flutter 附件的全屏播放器布局，沿用原视频画面、播放进度和进出全屏的窗口恢复。视频在前台播放且画面可用时保持屏幕唤醒。继续使用 Rust 附件原件校验。[v171 验证](../reports/ui-source/v171/validation.md)

2026-12-04 **v170 / dev160** 修正共用玻璃边光浮层的触摸传递，恢复图片附件的缩放操作。对照 Flutter 的 `InteractiveViewer` 补齐双指缩放惯性，沿用原图片边界、焦点定位和 Rust 附件校验。[v170 验证](../reports/ui-source/v170/validation.md)

2026-12-04 **v169 / dev159** 随身听增加系统音频多选入口。两种选择来源共用原文件名匹配和 Rust 导入事务。空曲库首次批量关联时优先导入匹配的 Windows 上次选曲，由 Rust 恢复播放列表顺序。[v169 验证](../reports/ui-source/v169/validation.md)

2026-12-04 **v168 / dev158** 对照 Flutter 的多文件选择，在随身听恢复面板批量关联 Windows 曲单中的原音频。Rust 标记原曲单中唯一的完整文件名，鸿蒙逐首复用原文件校验、导入回执与曲库事务。[v168 验证](../reports/ui-source/v168/validation.md)

2026-12-04 **v167 / dev157** 从 Windows 内容库备份恢复随身听的曲目顺序、曲名、歌手、已保存歌词及歌词偏好。鸿蒙通过系统文件选择器关联原音频，继续使用原 Rust 导入回执、文件校验、曲库事务及播放接口。[v167 验证](../reports/ui-source/v167/validation.md)

2026-12-04 **v166 / dev156** 按 Flutter 将共用弹窗边光绘制在模糊和内容上方。宽窄屏均复现并修正编辑器上沿外侧亮线，核对草稿和色彩罗盘边缘。沿用原有材质过渡、圆角计算与 Rust 库。[v166 验证](../reports/ui-source/v166/validation.md)

2026-12-04 **v165 / dev155** 对照 Flutter 的纯图片粘贴，鸿蒙在正文末尾插入已确认的图片引用并保留原文。沿用 Rust 附件回执和字段计数，超出正文容量的图片继续作为附件保存。[v165 验证](../reports/ui-source/v165/validation.md)

2026-12-04 **v164 / dev154** 对齐 Windows 内容库快照的外观恢复。鸿蒙沿用现有外观写入与确认逻辑，在导出前将最后一次确认的完整外观纳入 Rust 审计快照，并在恢复副本时读回。[v164 验证](../reports/ui-source/v164/validation.md)

2026-12-04 **v163 / dev153** 导入 Windows 备份时恢复工作台主题、组件材质与跟随关系、两侧面板布局、语言和系统字体名称。复用 Rust 审计快照和 Windows 工作台设置解码，鸿蒙沿用现有外观设置与保存逻辑。[v163 验证](../reports/ui-source/v163/validation.md)

2026-12-04 **v162 / dev152** 对照 Windows 草稿历史，导入备份时保留停用记录、归档状态和已释放附件的名称、长度及摘要。复用 Rust 备份校验、资料库选择、草稿历史和 JSON 导出。[v162 验证](../reports/ui-source/v162/validation.md)

2026-12-04 **v161 / dev151** 对照 Flutter 的 GFM 链接和代码阅读，鸿蒙沿用 Rust Markdown 投影与链接校验，为正文、列表和表格中的裸网址及邮箱生成链接。代码块可横向滚动，继续纳入原生正文选区。[v161 验证](../reports/ui-source/v161/validation.md)

2026-12-04 **v160 / dev150** 对照 Flutter 补齐视频和音频附件后缀，旧附件在预览时按文件名识别。沿用 Rust 草稿暂存和文件导出，预览核对附件长度和 SHA-256。解码失败关闭原播放器后可调用系统打开。[v160 验证](../reports/ui-source/v160/validation.md)

2026-12-04 **v159 / dev149** 卡片详情和编辑器预览将 Rust 的 Markdown 渲染结果接入鸿蒙原生连续选区，支持跨段拖选、全选和系统复制。[v159 验证](../reports/ui-source/v159/validation.md)

2026-12-04 **v158 / dev148** 对照 Flutter 组件材质页，鸿蒙将预览和应用操作放到玻璃参数上方，补齐样式预设、来源跟随关系和列表滚动恢复。沿用旧材质记录、外观偏好和共享玻璃过渡。[v158 验证](../reports/ui-source/v158/validation.md)

2026-12-04 **v157 / dev147** 接通 Flutter 的透明画布染色，以及独立组件的主题染色和圆角继承。沿用鸿蒙色彩罗盘、外观偏好和材质草稿，旧记录中的数值圆角按显式设置读取。[v157 验证](../reports/ui-source/v157/validation.md)

2026-12-04 **v156 / dev146** 对照 Flutter 的 `ColorCompassDialog`，三个配色入口共用玻璃弹窗和 HSV 色盘。主题可实时预览，HEX 预览与应用分开，组件色仍随材质草稿提交。复用现有的外观偏好保存和材质过渡。[v156 验证](../reports/ui-source/v156/validation.md)

2026-12-04 **v155 / dev145** 对照 Flutter 卡片入口和弹窗焦点，鸿蒙为卡片标题提供原生键盘操作，并在详情或新建编辑器退出后恢复原先聚焦的卡片标题或搜索框。详情读取、草稿确认和卡片提交沿用现有 Rust 接口。[v155 验证](../reports/ui-source/v155/validation.md)

2026-12-04 **v154 / dev144** 对照 Flutter `StudioDialog` 和附件预览，按标题与操作区实际高度分配画面空间，矮窗口将播放与进度条分开。沿用 Rust 附件读回与原件校验。[v154 验证](../reports/ui-source/v154/validation.md)

2026-12-04 **v153 / dev143** 对照 Flutter 粘贴逻辑，正文按成功转换的结果选取表格 XML、HTML、纯文本和 RTF。沿用 Rust 剪贴板转换、原件导入、图片校验与草稿确认。[v153 验证](../reports/ui-source/v153/validation.md)

2026-12-04 **v152 / dev142** 对照 Flutter `StudioDialog` 对系统输入区的处理，页面随软键盘缩放，编辑器正文可滚动到当前光标。沿用 Rust 草稿事务和卡片保存接口。[v152 验证](../reports/ui-source/v152/validation.md)

2026-12-04 **v151 / dev141** 对照 Flutter `StudioDialog` 的可滚动正文和底部操作布局，调整详情、草稿审阅与编辑器。沿用现有 Rust 卡片和草稿功能。[v151 验证](../reports/ui-source/v151/validation.md)

2026-12-04 **v150 / dev140** 对照 Flutter 草稿恢复，将标题已使用的原生选区回放扩展到正文、实验假设和观察。继续使用现有 Rust 草稿记录保存文本及选区。[v150 验证](../reports/ui-source/v150/validation.md)

2026-12-04 **v149 / dev139** 对照 Flutter 的玻璃装饰插值，鸿蒙共用面板和独立材质预览的外阴影与圆角、普通边线使用同一帧。宽窄屏采样覆盖概览引导和详情弹窗。[v149 验证](../reports/ui-source/v149/validation.md)

2026-12-04 **v148 / dev138** 对照 Flutter 的凹陷表面和输入边框绘制，鸿蒙将风格、凹陷深度和输入边线纳入共享材质动画。标准包沿用 v147 的两种架构 Rust 静态库。[v148 验证](../reports/ui-source/v148/validation.md)

2026-12-04 **v147 / dev137** 参照 Flutter 的玻璃装饰插值，将圆角纳入材质过渡。工作台、设置、详情、草稿及材质预览的外轮廓与边线同步更新。[v147 验证](../reports/ui-source/v147/validation.md)

2026-12-04 **v146 / dev136** 对照 Flutter 工作台的菜单弹层，鸿蒙为分区、排序、阶段和卡片菜单共用主题与快捷键处理。排序和阶段选择沿用现有 Rust 查询与卡片更新。[v146 验证](../reports/ui-source/v146/validation.md)

2026-12-04 **v145 / dev135** 对照 Flutter 的草稿交接字段，鸿蒙将分类和项目阶段分别展示为可复制的原始字段。待核对编辑的结果可直达同一 Rust 提案的交接详情，返回时保留原核对结果。[v145 验证](../reports/ui-source/v145/validation.md)

2026-12-04 **v144 / dev134** 对照 Flutter 工作台的恢复菜单，鸿蒙用同一入口打开四项恢复页面。由工作台直达的恢复页面关闭后返回工作台，沿用原有草稿、请求和导入决定的读取与核对。[v144 验证](../reports/ui-source/v144/validation.md)

2026-12-04 **v143 / dev133** 对照 Flutter 下拉菜单的弹层与焦点行为，鸿蒙将分类和阶段菜单纳入弹层退出顺序。选择后仍走原有的分类、阶段和草稿保存路径。[v143 验证](../reports/ui-source/v143/validation.md)

2026-12-04 **v142 / dev132** 对照 Flutter 的分类与阶段下拉框，鸿蒙全宽字段共用主题填色、浮动标签描边与原生选单。继续使用既有的 Rust 分类变更、阶段提交、批量勾选和草稿保存。[v142 验证](../reports/ui-source/v142/validation.md)

2026-12-04 **v141 / dev131** 标题改用支持选区回放的 ArkUI 原生单行编辑控件，继续使用原有 Rust 草稿记录与输入校验。宽窄屏均验证了 ASCII 与组合字符选区替换、光标插入及重启恢复。[v141 验证](../reports/ui-source/v141/validation.md)

2026-12-04 **v140 / dev130** 对照 Flutter 弹窗路由的键盘焦点，将鸿蒙 Tab、Esc 和工作台快捷键的作用范围绑定到当前弹窗层级。草稿恢复后的标题选区回放仍待修复。[v140 验证](../reports/ui-source/v140/validation.md)

2026-12-03 **v139 / dev129** 对照 Flutter 区分首次打开编辑器与恢复草稿的标题焦点。新建与首次编辑使用当前编辑器的焦点请求，草稿继续使用原有选区恢复机制。[v139 验证](../reports/ui-source/v139/validation.md)

2026-12-03 **v138 / dev128** 对照 Flutter 卡片详情的「问 Codex」及底部操作顺序。关闭详情后按当前卡片和修订进入助手，沿用既有引用、会话及发送确认。[v138 验证](../reports/ui-source/v138/validation.md)

2026-12-03 **v137 / dev127** 对照 Flutter 未建立选区时的文末插入规则。鸿蒙在草稿尚未记录选区且系统确认光标在文末时允许粘贴，继续沿用 Rust 表格转换和原件保存。[v137 验证](../reports/ui-source/v137/validation.md)

2026-12-03 **v136 / dev126** 对照 Flutter 的 `PasteTextIntent`，正文输入框将系统交付的表格文本接到现有 Rust 转换、原件校验和草稿写入。预检覆盖替换后的完整正文，转换期间移动选区或切换输入目标会停止粘贴。[v136 验证](../reports/ui-source/v136/validation.md)

2026-12-03 **v135 / dev125** 参照 Flutter `StyledInputBorder`，编辑器标题、实验字段和 Codex 常用文本框共用主题描边。沿用 ArkUI 原生输入，绘制按字段实测尺寸裁剪，并为新拟态、黏土和工业风复用现有凹陷绘制。[v135 验证](../reports/ui-source/v135/validation.md)

2026-12-03 **v134 / dev124** 对照 Flutter 的原卡草稿审阅，鸿蒙将 Codex 拆解建议作为 Markdown 清单追加到相同卡片的编辑草稿。沿用 Rust 插件的建议转换、原卡版本校验和草稿保存事务。[v134 验证](../reports/ui-source/v134/validation.md)

2026-12-03 **v133 / dev123** 对照 Flutter 的 Codex 卡片引用目录，鸿蒙可浏览全部可引用的标题。列表滚动时按需渲染，点选时沿用 Rust 的单卡读取，保存核对后的当前卡片版本。[v133 验证](../reports/ui-source/v133/validation.md)

2026-12-03 **v132 / dev122** 对照 Flutter 的 `GlassMaterialTween`，共享玻璃面板使用同一次 360 毫秒过渡绘制底色、模糊、普通边线和液体边光。材质预览采用同一规则，快速反向切换以显示中的状态为起点。[v132 验证](../reports/ui-source/v132/validation.md)

2026-12-03 **v131 / dev121** 参照 Flutter 内容保护与启动恢复页，使用统一圆角的整行操作、图标和分组说明。明确区分鸿蒙内容库备份、保护文件和 Windows 导入，沿用 Rust 的选库、签名身份校验及新库发布流程。[v131 验证](../reports/ui-source/v131/validation.md)

2026-12-03 **v130 / dev120** Windows 资料库导入覆盖活动草稿及其所选附件。鸿蒙按原 Windows 草稿模型读取正文及编辑状态，并通过现有 Rust 草稿日志恢复编辑。基准冲突时保留为独立副本。[v130 验证](../reports/ui-source/v130/validation.md)

2026-12-03 **v129 / dev119** 支持将 Windows 内容库备份中的卡片、待办、回收站与附件导入新建的鸿蒙资料库。沿用 Windows 原快照格式、Rust 卡片及附件校验，并复用原有 V1 待办到 V2 的迁移逻辑。[v129 验证](../reports/ui-source/v129/validation.md)

2026-12-03 **v128 / dev118** 对照 Windows 的启动选库。鸿蒙支持新建私有内容库、从多个已登记库中选择，以及启动失败后访问其他可用库。恢复副本会保留在选库列表。[v128 验证](../reports/ui-source/v128/validation.md)

2026-12-03 **v127 / dev117** 沿用 Windows 快照的分块归档格式，鸿蒙可备份内容库和 HUKS 保护文件，校验后恢复为独立资料库，并在重启后切回原库。[v127 验证](../reports/ui-source/v127/validation.md)

2026-12-03 **v126 / dev116** 对照 Windows 的内容保护。鸿蒙以 HUKS 保护签名密钥，固定内容库身份与写入租约，复用 Rust 原有封存格式。新库自动启用，已有库通过设置确认后在重启时启用。[v126 验证](../reports/ui-source/v126/validation.md)

2026-12-03 **v125 / dev115** 对照 Windows 的 PDF 单页文字识别。鸿蒙沿用 PDFKit 或 Rust Hayro 渲染，可对缺少文字层的页使用系统 OCR。送给模型的页图继续受连接预算约束。[v125 验证](../reports/ui-source/v125/validation.md)

2026-12-03 **v124 / dev114** 对照 Flutter 的 Codex 输入区，加入卡片引用标签、操作标签和键盘发送确认。在会话元数据中保存上次确认的目标，继续沿用获批端点、卡片引用范围和 Rust HTTP 请求。[v124 验证](../reports/ui-source/v124/validation.md)

2026-12-03 **v123 / dev113** 对照 Flutter 的会话按需读取。鸿蒙打开当前会话时异步读取其问答，切换会话后停止旧会话的后续读取。发送继续沿用既有 Codex 权限与 Rust 请求实现。[v123 验证](../reports/ui-source/v123/validation.md)

2026-12-03 **v122 / dev112** 对照 Flutter 的逐轮记录、流式保存和生成时会话切换。鸿蒙迁移旧版会话文件，用索引一次提交变更，沿用 Rust HTTP 插件及现有发送确认。[v122 验证](../reports/ui-source/v122/validation.md)

2026-12-03 **v121 / dev111** 对照 Flutter 的 API 模型连接表单。鸿蒙沿用 Windows 的 Rust HTTP 转发插件、端点批准及鸿蒙系统密钥库，在 Codex 内完成地址解析、凭据保存和审批。[v121 验证](../reports/ui-source/v121/validation.md)

2026-12-03 **v120 / dev110** 对照 Flutter 的 Codex 模型选择器。鸿蒙沿用会话记录以及 Rust 插件的端点审批、HTTP 任务和取消回执，在会话内按 API 地址保存所选模型。[v120 验证](../reports/ui-source/v120/validation.md)

2026-12-03 **v119 / dev109** 对照 Flutter 的长文编辑、问题摘要、回答展示和聊天滚动。鸿蒙沿用会话草稿与 Rust Markdown 预览，统一长问题和附件文本分页的 Unicode 偏移。[v119 验证](../reports/ui-source/v119/validation.md)

2026-12-03 **v118 / dev108** 对照 Flutter 的 Codex 会话菜单和归档窗口。鸿蒙沿用现有会话记录、卡片引用和 Rust 助手插件，新增会话管理及草稿恢复。[v118 验证](../reports/ui-source/v118/validation.md)

2026-12-03 **v117 / dev107** 对照 Flutter 的右栏卡片拖放和面板切换。鸿蒙沿用现有卡片拖动、外观偏好和 Codex 会话存储，通过拖放加入卡片引用。[v117 验证](../reports/ui-source/v117/validation.md)

2026-12-03 **v116 / dev106** 对照 Flutter 的系统语言选项和英语回退。保留旧版已保存的明确语言，补齐工作台、草稿及外观面板的一批九语文案。[v116 验证](../reports/ui-source/v116/validation.md)

2026-12-03 **v115 / dev105** Codex PDF 引用新增纯 Rust 的页文字层提取和渲染。原生后台读取经过摘要校验的文件描述符，保留原有的连接预算和单轮引用范围。[v115 验证](../reports/ui-source/v115/validation.md)

2026-12-03 **v114 / dev104** 对照 Windows 的附件引用协议，助手接入文本、Open XML、OpenDocument 和图片读取。沿用 Rust 的附件修订、长度与摘要校验，支持 ImageKit 图片预览，并为提供 PDFKit 的设备接入 PDF 页预览。[v114 验证](../reports/ui-source/v114/validation.md)

2026-12-03 **v113 / dev103** 接入 Windows test.58 的 Codex 卡片会话。原 Rust 插件负责生成会话请求和草稿建议。鸿蒙复用获批 HTTP 插件、端点和现有编辑器，按单次确认读取引用版本。[v113 验证](../reports/ui-source/v113/validation.md)

2026-12-03 **v112 / dev102** 对照 Windows test.58，删除确认后工作台直接提供撤销。鸿蒙按删除回执定位原卡片的已删除修订，复用 Rust 的恢复操作及 8 秒期限。[v112 验证](../reports/ui-source/v112/validation.md)

2026-12-03 **v111 / dev101** 普通附件按 Windows 的点按行为交给系统默认应用。沿用原 Rust 附件读取和校验，外部应用接收只读副本。系统预览和另存仍可从附件行进入。[v111 验证](../reports/ui-source/v111/validation.md)

2026-12-03 **v110 / dev100** 保留服务发布表单的当前输入，运行页在审批更新后重新读取可用端点。端点凭据的有效期从 Rust 原有审批检查取得。[v110 验证](../reports/ui-source/v110/validation.md)

2026-12-03 **v109 / dev99** 接入受保护的服务端 TLS 身份管理。复用原库记录、修订和撤销，使用鸿蒙应用的 HUKS 密钥保护证书和私钥。[v109 验证](../reports/ui-source/v109/validation.md)

2026-12-03 **v108 / dev98** 服务出站复用 Windows 的端点选择摘要、资源目录和 HTTP I/O 帧，沿用鸿蒙已审批的 HTTP 客户端、HUKS 凭据入口和原库回执。[v108 验证](../reports/ui-source/v108/validation.md)

2026-12-03 **v107 / dev97** 服务运行页按原生状态刷新 TLS 配对、绑定结果、任务及字节计数与停止确认。[v107 验证](../reports/ui-source/v107/validation.md)

2026-12-03 **v106 / dev96** 按 Windows test.58 接入服务运行面板、认证监听、请求回执与结果查询。复用原版 HTTP/TLS 监听和幂等记录，鸿蒙继续使用同一个库所有者执行插件请求。[v106 验证](../reports/ui-source/v106/validation.md)

2026-12-03 **v105 / dev95** 按 Windows test.58 的服务管理页接入身份令牌、服务配置和发布审批，复用现有 Rust 配置和授权记录。[v105 验证](../reports/ui-source/v105/validation.md)

2026-12-03 **v103 / dev93** 复用 Windows test.58 的 OAuth 授权码流程、回调校验、凭据格式和刷新事务。鸿蒙接入系统浏览器、HUKS 和现有 HTTP 端点权限。[v103 验证](../reports/ui-source/v103/validation.md)

2026-12-03 **v102 / dev92** 复用 Windows test.58 的文件变更 Rust 协议和路径校验。原始计划与回执容量在一次事务内保存，模拟器已复现共享目录原子发布失败。[v102 验证](../reports/ui-source/v102/validation.md)

2026-12-03 **v101 / dev91** 对照 Windows test.58 的目录变化观察面板，复用其 Rust 观察协议和 SDK 客户端。鸿蒙以系统选中的目录描述符捕获直属变更，逐批核对序号与摘要。[v101 验证](../reports/ui-source/v101/validation.md)

2026-12-03 **v100 / dev90** 对照 Windows test.58 的卡片内容任务弹窗，接入创建、编辑、读取和操作查询。Rust 保存复核时的精确命令，运行时沿用共享 Workbench 协议、Wasmi 执行器和提交回执。[v100 验证](../reports/ui-source/v100/validation.md)

2026-12-03 **v99 / dev89** 对照 Windows test.58 的目录读取表单，复用其两套目录 Rust 协议和原样 SDK 客户端。鸿蒙以只读目录描述符捕获单层元数据，沿用 Wasmi 运行器和独立的 FileList 批准。[v99 验证](../reports/ui-source/v99/validation.md)

2026-12-03 **v98 / dev88** 依据 Windows test.58 的文件任务表单和校验流程，接入系统选中文件的只读句柄。复用共享 Rust 的 I/O v1 Read／Finish 帧和现有 Wasmi 运行器；任务执行和回执受插件版本、文件权限、耗时与字节预算约束。[v98 验证](../reports/ui-source/v98/validation.md)

2026-12-03 **v97 / dev87** 复用 Windows 的凭据记录、修订校验与定向撤销机制。新增鸿蒙 HUKS 加密提供方，批准端点的应用网络层负责读取请求头凭据。[v97 验证](../reports/ui-source/v97/validation.md)

2026-12-03 **v96 / dev86** 沿用 Windows test.58 的 SSE 请求条件、响应类型判定与分段读取。ArkUI 读取同一任务的响应片段，跨分段解码 UTF-8，完整结果沿用共享 I/O 协议交付。[v96 验证](../reports/ui-source/v96/validation.md)

2026-12-03 **v95 / dev85** 执行 test.58 的 HTTP 转发插件。复用 Rust I/O 帧和端点权限记录，沿用桌面 HTTP 客户端的 DNS 校验和连接约束，扩展现有 Wasmi 任务解释器。[v95 验证](../reports/ui-source/v95/validation.md)

2026-12-03 **v94 / dev84** 对齐 Windows test.58 的网络与文件权限、端点表单和批准列表。复用 Rust 的 IO 权限子集、端点记录、版本校验和原库事务。[v94 验证](../reports/ui-source/v94/validation.md)

2026-12-02 **v93 / dev83** 接入依赖转换结果驱动的正文编辑。Rust 绑定已核对的输出、插件版本、依赖注册表和卡片原始版本，确认后由现有工作台写入并返回回执。[v93 验证](../reports/ui-source/v93/validation.md)

2026-12-02 **v92 / dev82** 接入 Windows SDK 的卡片命令协议。卡片详情可确认插件、目标和任务，Rust 按具体卡片或附件授权。依赖结果驱动的编辑事务与平台服务仍待对齐。[v92 验证](../reports/ui-source/v92/validation.md)

2026-12-02 **v88 / dev78** 转换插件沿用 Rust 包目录、版本注册表、任务调用和输出校验。原版 Rust、C、C++ SDK 包共用与主题插件相同的 Wasmi 执行逻辑。设置页按包版本确认导入，启用决策可在重启后读回。[v88 验证](../reports/ui-source/v88/validation.md)

2026-12-02 **v87 / dev77** 主题插件复用 Rust 的 Morrow 包解码、摘要目录与任务结果校验。ArkUI 使用系统选择器确认导入，按 Windows 主题协议读取明暗配色和概览插画，恢复上次启用的主题及材质选项。[v87 验证](../reports/ui-source/v87/validation.md)

2026-12-02 **v86 / dev76** 随身听接入 test.58 随附的音频容器解码模块。Rust 从获授权的文件描述符解码，验证后的标准音频字节沿用原曲库的摘要、原请求和恢复流程。[v86 验证](../reports/ui-source/v86/validation.md)

2026-12-02 **v85 / dev75** 共享玻璃阴影按 Flutter 的原圆角轮廓排除面板内部，并在 6 vp 绘制范围内淡出。产品包两种架构的 Morrow 原生库与 dev.74 逐字节一致。[v85 验证](../reports/ui-source/v85/validation.md)

2026-12-02 **v84 / dev74** 编辑保存恢复沿用 Rust 的原请求、卡片版本、发布草稿和正式提交回执。取消已签发的原请求时，由同一事务占用原操作标识。已有较新的完整输入可以接到草稿交接流程。[v84 验证](../reports/ui-source/v84/validation.md)

2026-12-02 **v83 / dev73** 草稿交接恢复按原保存回执、交接计划和草稿事务判断当前状态。继续时复用已记录的步骤，确认前核对当前草稿版本和原操作。取消保留原草稿及交接记录。[v83 验证](../reports/ui-source/v83/validation.md)

2026-12-02 **v82 / dev72** 草稿历史沿用 Rust 的草稿记录、附件预留记录和事务回执。归档将已停用草稿及已关闭的关联记录移出日常计数，原记录仍可查看。HMOS 的 JSON 导出保留原文和历史元数据。[v82 验证](../reports/ui-source/v82/validation.md)

2026-12-02 **v81 / dev71** 复用 Windows 附件放弃决定的 Protobuf 模型。HMOS 用现有 Rust 导入日志核对原请求、草稿版本和放弃回执，清理单独核对。[v81 验证](../reports/ui-source/v81/validation.md)

2026-12-02 **v80 / dev70** 草稿回顾复用 Rust 的当前记录读取及附件原件校验。查看、恢复编辑和导出分别核对已选版本，草稿发生变化时回到列表重新选择。[v80 验证](../reports/ui-source/v80/validation.md)

2026-12-02 **v79 / dev69** 草稿导出沿用 Rust 的草稿版本、请求摘要与附件原件校验。系统选择器保存后，HMOS 读回目标并验证归档摘要。[v79 验证](../reports/ui-source/v79/validation.md)

2026-12-02 **v78 / dev68** 手动查找保留原导入身份及歌词原文。播放推进曲库版本后，HMOS 重新读取原曲歌词，并通过原 Rust 曲库事务提交候选。[v78 验证](../reports/ui-source/v78/validation.md)

2026-12-02 **v77 / dev67** 歌词全文保留原文与来源，查询继续绑定发起查找的曲目。两处窗口沿用 Rust 曲库的歌词读取、保存和回执核对。[v77 验证](../reports/ui-source/v77/validation.md)

2026-12-02 **v76 / dev66** 图片和音视频预览复用工作台弹窗组件与外观参数。附件原件校验沿用原 Rust 路径，播放器先释放文件描述符，随后才清理预览临时文件。[v76 验证](../reports/ui-source/v76/validation.md)

2026-12-02 **v75 / dev65** 附件图片沿用完整原件核验和预览缓存。滚轮缩放锚定鼠标下的图像位置，快速拖动按 Flutter 的平移衰减，重新触摸、复位、切到后台或关闭时停止余下帧。[v75 验证](../reports/ui-source/v75/validation.md)

2026-12-02 **v74 / dev64** 新增音乐文件夹授权入口。自动匹配到的 LRC 沿用 Rust 曲库的原导入身份、歌词摘要和恢复流程。目录只读取直接子文件，单次最多导入 20 首。[v74 验证](../reports/ui-source/v74/validation.md)

2026-12-02 **v73 / dev63** 实验卡以实际列表位置显示编号，卡片菜单也按该位置执行前移或后移。TripleFold 项目页在宽屏独立测试库完成跨列重排并重启读回。[v73 验证](../reports/ui-source/v73/validation.md)

2026-12-02 **v72 / dev62** 卡片排版收回原底栏，通过卡片主体长按排序、卡片内菜单操作。项目与实验阶段使用透明文字入口，项目的下一步入口进入详情。窄屏页脚与快捷记录分别占用各自区域。[v72 验证](../reports/ui-source/v72/validation.md)

2026-12-02 **v71 / dev61** 工作台以卡片首次保存作为「最近添加」依据，收藏和标题排序沿用 Rust 的主排序规则。同一库升级、重启及更新收藏后均验证了实际显示顺序。[v71 验证](../reports/ui-source/v71/validation.md)

2026-12-02 **v70 / dev60** 收藏页的新建入口与 Windows 一样默认收藏。可选字段保留在新建草稿里，首次保存时由 Rust 校验。既有草稿和已准备的保存请求可按原内容恢复。[v70 验证](../reports/ui-source/v70/validation.md)

2026-12-02 **v69 / dev59** 新项目以「推进中」开始，已有卡片移入项目以「计划中」开始。九语选项仍通过既有分类和阶段标识接入原 Rust 保存事务。[v69 验证](../reports/ui-source/v69/validation.md)

2026-12-02 **v68 / dev58** 对齐正文编辑与预览的自适应高度和宽屏双列。继续使用既有正文草稿、授权粘贴和 Rust Markdown 解析。[v68 验证](../reports/ui-source/v68/validation.md)

2026-12-02 **v67 / dev57** 对齐 Flutter 新卡草稿的待办跨屏排序。行仍写入现有换行草稿字段，输入框按当前行内容刷新，保留已接受文字。[v67 验证](../reports/ui-source/v67/validation.md)

2026-12-02 **v66 / dev56** 详情和编辑器中的已保存待办共用长按预览和边缘滚动。落点使用滚动后的行边界，继续沿用原 TaskId 和卡片修订保存。[v66 验证](../reports/ui-source/v66/validation.md)

2026-12-02 **v65 / dev55** 对照 Flutter Markdown 和附件组件，等宽表格随行内最长内容撑高，图片保留在正文中的位置，详情和草稿共用附件行。附件预览沿用按卡片修订或草稿身份校验原件的链路。[v65 验证](../reports/ui-source/v65/validation.md)

2026-12-02 **v64 / dev54** 工作台分批读取同一数据库快照，保存后按卡片身份和修订更新列表。Rust 查询接原有快照游标，保留完整正文和附件名参与搜索。[v64 验证](../reports/ui-source/v64/validation.md)

2026-12-02 **v63 / dev53** 对齐 Flutter 工作台筛选、排序和搜索状态。ArkUI 预编辑文字由输入框保留，搜索只使用确认的文字。筛选按钮随宽度换行，右侧排序按钮打开带当前选项标记的菜单。[v63 验证](../reports/ui-source/v63/validation.md)

2026-12-02 **v62 / dev52** 对齐 Flutter 卡片附件摘要、收藏缩略图和导入按钮。缩略图沿用 Rust 按当前卡片修订读取附件的能力，复核原件长度和 SHA-256 后才显示。[v62 验证](../reports/ui-source/v62/validation.md)

2026-12-02 **v61 / dev51** 按 Flutter 的长按排序对齐卡片拖动预览、前后插入线和边缘滚动。沿用分区顺序存储及按卡片身份移动的规则。[v61 验证](../reports/ui-source/v61/validation.md)

2026-12-02 **v60 / dev50** 卡片详情直接使用 Rust 的 TaskId 命令。新增和重命名使用同一字段校验，排序、移除和批量完成按原卡片修订核对结果。[v60 验证](../reports/ui-source/v60/validation.md)

2026-12-02 **v59 / dev49** 随身听复用七种样式的滑块和共用折叠组件。曲目菜单按原曲目身份调用已有排序、播放和移除操作，进度跳转绑定实际播放会话。[v59 验证](../reports/ui-source/v59/validation.md)

2026-12-02 **v58 / dev48** 已选择的同名 LRC 通过文件名、UTF-8 长度与 SHA-256 绑定到原导入。保存时先采用该 LRC，再考虑内嵌歌词和在线补全。[v58 验证](../reports/ui-source/v58/validation.md)

2026-12-02 **v57 / dev47** 复用共用图片仓库导入歌曲封面，接通当前封面和播放列表两个入口。图片按曲目保存并在播放卡片内裁切显示。[v57 验证](../reports/ui-source/v57/validation.md)

2026-12-02 **v56 / dev46** 歌词搜索按歌名和歌手预填，候选显示专辑、歌词类型和时长。自动补全复用 Rust 的标题、歌手、时长和歧义匹配规则。[v56 验证](../reports/ui-source/v56/validation.md)

2026-12-02 **v55 / dev45** 随身听复用 Rust 曲库的导入和恢复流程，保存已校验音频中的曲名、歌手、可读时长和内嵌歌词。[v55 验证](../reports/ui-source/v55/validation.md)

2026-12-02 **v54 / dev44** 三种玻璃材质的颜色、模糊和光边沿 Windows 的 360 毫秒曲线切换。宽屏完成中间帧和快速往返采样。[v54 验证](../reports/ui-source/v54/validation.md)

2026-12-02 **v53 / dev43** 工作台、设置和弹层的玻璃阴影裁剪到面板外 6 vp，前后采样确认多处分区的溢出阴影收回。[v53 验证](../reports/ui-source/v53/validation.md)

2026-12-02 **v52 / dev42** 设置滑块使用七种风格的轨道和滑块形状。拖动全局设置时实时预览，松手后保存。[v52 验证](../reports/ui-source/v52/validation.md)

2026-12-02 **v51 / dev41** 详情、编辑器和网络素材共用淡入淡出与缩放动画。动画可以从当前进度退出，编辑器在原视图卸载后释放输入焦点和键盘。[v51 验证](../reports/ui-source/v51/validation.md)

2026-12-02 **v50 / dev40** 详情、编辑器和网络素材采用共用弹层样式。编辑器标题的强调色边线只在当前标题字段获得焦点时显示。Esc 调用现有关闭流程。[v50 验证](../reports/ui-source/v50/validation.md)

2026-12-02 **v49 / dev39** 非透明画布开启液体玻璃时绘制整层玻璃，透明画布保留外缘光效。概览插图和默认画布沿用主题色与灰度。[v49 验证](../reports/ui-source/v49/validation.md)

2026-12-02 **v48 / dev38** 液体玻璃边缘采用 Flutter 的光源坐标和按下动画。草稿、详情和编辑器弹层在纯色画布下使用同一底色。[v48 验证](../reports/ui-source/v48/validation.md)

2026-12-02 **v47 / dev37** 侧栏和外观面板收放时保留各自视图。宽屏导航使用分组、可滚动侧栏和可截断的面包屑。收放状态保存到既有外观偏好。[v47 验证](../reports/ui-source/v47/validation.md)

2026-12-02 **v46 / dev36** 补齐提示轮换、小事清单和组件文案编辑。采用 Flutter 的提示顺序和小事条目标识规则，沿用 HMOS 外观偏好确认保存流程。[v46 验证](../reports/ui-source/v46/validation.md)

2026-12-02 **v45 / dev35** 为各分区摘要独立配置玻璃材质并对齐收藏记录与附件计数。旧版保存过的共享材质继续作为未配置分区的来源。[v45 验证](../reports/ui-source/v45/validation.md)

2026-12-02 **v44 / dev34** 补齐工作台和设置的双向画布过渡并保留滚动位置。正文保留外部面板边线，移除文本区的重复框线。[v44 验证](../reports/ui-source/v44/validation.md)

2026-12-02 **v43 / dev33** 快捷记录直接保存项目、实验和收藏等分区的新卡片。保存失败时可用既有草稿和请求核对流程继续处理。收藏标记与新卡片同次提交。[v43 验证](../reports/ui-source/v43/validation.md)

2026-12-02 **v42 / dev32** 为组件接入右键、Shift+F10 和菜单键。卡片长按、右键和更多按钮共用操作。菜单可打开对应组件的独立材质设置。[v42 验证](../reports/ui-source/v42/validation.md)

2026-12-01 **v41 / dev31** 接通工作台搜索、新建想法和退出设置的快捷键。键盘新建复用现有草稿路径，标题获得输入焦点。[v41 验证](../reports/ui-source/v41/validation.md)

2026-12-01 **v40 / dev30** 纹理 GIF 共用视频的播放控制。播放偏好经确认保存后生效，并在应用重开时恢复。[v40 验证](../reports/ui-source/v40/validation.md)

2026-12-01 **v39 / dev29** 加入「网络采集」入口、媒体地址与类型选择，应用确认保存后恢复当前直链素材。[v39 验证](../reports/ui-source/v39/validation.md)

2026-12-01 **v38 / dev28** 接通纹理视频的背景声音开关。打开声音后视频接管音频，关闭声音或暂停视频后，随身听可手动继续。API26 x86_64 模拟器实测。[v38 验证](../reports/ui-source/v38/validation.md)

2026-12-01 **v37 / dev27** 接通本地纹理导入，实测 PNG 恢复、GIF 动画、MP4 绘制，以及坏图片和取消后保留当前素材。[v37 验证](../reports/ui-source/v37/validation.md)

2026-12-01 **v36 / dev26** 对齐玻璃边线、三个样式的亮侧阴影与弹层材质，并在 API26 x86_64 模拟器验证浅色新拟态首页和弹层布局。[v36 验证](../reports/ui-source/v36/validation.md)

2026-12-01 **v34 / dev24** 已把 Flutter 的字体选择与预览接入实际 ArkUI 设置页。TTF、OTF 导入、取消、恢复默认、坏文件拒绝及 TTF 重启恢复通过 API26 x86_64 模拟器验证。全页面字体、宽屏和真实 ARM64 运行仍待验证。[v34 验证](../reports/ui-source/v34/validation.md)

以下各轮摘要保留当时的验证范围。

2026-10-09 **v33 当前检查点**：待确认任务在详情和现有卡编辑器均提供“确认已完成 / 确认未完成”，不再由普通勾选框推断方向。决定绑定原卡快照、实际 TaskId、CAS 与页面归属，未知结果保留原请求，迟到或不完整回执不能清除它。外观设置已接入独立 `AppearancePreferences`：读取失败禁写，保留未知 JSON 值的原 literal；保存必须通过原字节核对、put、flush 和准确读回。同 namespace 的跨页面在途调用保持屏障，未知结果须显式核对，再单独保存预览。

发布前完整实际 ETS/tool **1291/1291 PASS，0 fail/skip/cancel**，53 测试文件、171 输入前后一致；完整 API26 **SUCCESS /36.467s**，34 tasks全执行，325复制/368仓库来源精确核对。九语检查改用真实 Flutter 源固定fixture，默认不依赖本地build；12项无build隔离检查PASS，整套53文件的干净clone资格未验。字体导入本轮只有实际源/SDK设计审计，尚未实施。版本 **dev23/1000023**，HAP **31,564,598B /39F2E8A1…**，未签名、未安装。产品源/SDK/HAP保持不变，283 native来源和双ABI静态库精确复用v29，本轮无新Rust构建或测试资格。完整结果见 [v33 验证](../reports/ui-source/v33/validation.md)。

本轮设备观察实际安装的是已交付 v32 的 **dev22/1000022**、HAP **06342B5C…**，首页仍显示14张卡、4份草稿。新拟态首页对照确认额外内侧 raised 轮廓消失，搜索保留真实凹陷；七风格首页/设置观察单独记录。该旧包不授予 v33 新任务或外观持久化设备资格，也不证明所有页面未知框线已修复。真实音乐选择/授权/声音/seek/后台/重启、任务原请求重启持久化、全页面像素、第二外侧光阴影、签名/ARM64/protected 与完整 Flutter/Windows 对齐仍 **OPEN**。交付仅 `codex/ArkTsUI`，不并入主线。

以下 v32 及更早段落保留为历史；旧段落中的“当前”、安装状态和资格仅指其当轮范围。最新资格以上述 v33、当前表及验证记录为准。

2026-10-09 **v32 当前检查点**：按 Flutter `Glass` 的普通 depth=0 设计，移除普通面板及候选材质预览叠加的 raised 轮廓；搜索保留设计要求的凹陷，与音乐共用 `RecessedGlassRelief`。搜索使用自己的材质/depth/radius 与 -1 倍数，音乐内层使用全局色盘/depth/radius 与 -0.8 倍数，外层组件材质覆盖仍独立。主阴影按 SDK 物理 px 转换且 `fill=false`，候选预览按自身材质模式绘制。这是源码设计差异的修正候选，**不宣称所有界面未知框线已修复或完整 UI 追平**；第二外侧光阴影及父容器裁剪方案仍 **OPEN**。

完整实际 ETS/tool **1168/1168 PASS，0 fail/skip/cancel**，49 测试文件、156 模型输入前后一致；API26 **SUCCESS /40.621s**，34 tasks 全执行，324 复制/367 仓库输入精确，九项实际产品模块均检查并 emit（含 `RecessedGlassRelief`），四项包内原生库与本次 stripped outputs 核对 PASS。283 native 来源和双 ABI 静态库精确复用 v29，本轮无新 Rust 构建或测试资格。版本 **dev22/1000022**，HAP **31,442,946B /06342B5C…**，unsigned/uninstalled。

本轮实际安装并启动的是上一轮 **dev21/1000021**；DocumentPicker 两次进入 Download 后关闭，未观察到选中文件，尚无已确认的音乐导入或播放证据。该设备观察不授予 dev22 新绘制资格，也不能据此确定提供者缺陷。dev22 全界面/全样式像素、真实声音/seek/后台/重启验收均 **NOT_RUN**；在线歌词、解密、封面、原件 GC/protected、签名/ARM64 与完整 Flutter/Windows 对齐保持 **OPEN**。仅推送 `codex/ArkTsUI`，不并入主线，见 [v32 验证](../reports/ui-source/v32/validation.md)。

以下 v31 及更早段落保留为历史；旧段落中的“当前”、设备状态和资格仅指其当轮范围。最新资格以上述 v32、当前表及验证记录为准。

2026-10-09 **v31 当前检查点**：补齐音乐内层七种 Flutter 风格，当前曲目及选中行保持透明，flat 不增加框线；Index 传入实际色盘 surface。完整原导入请求须写入、fsync、关闭全部确认后才派发 Native begin，恢复保留原 IDs/CAS 并显式核对。同一页面的文件选择器往返使用一次性 ticket，返回前台后重读实际曲库；歌词目标变化时保留原目标下的完整原文。

完整实际 ETS/tool **1158/1158 PASS，0 fail/skip/cancel**，48 测试文件、153 输入前后一致；API26 **SUCCESS /33.904s**，34 tasks 全执行，323 复制/366 仓库输入一致，八音乐模块实际检查并 emit，四项包内原生库核对 PASS。283 native 来源和双 ABI 静态库精确复用 v29，本轮没有新 Rust 构建或测试资格。版本 **dev21/1000021**，HAP **31,438,704B /92258D5D…**，unsigned/uninstalled。

新版本设备验收 **NOT_RUN**；现有模拟器已安装上一轮 dev20，旧草稿全文读回和 dev20 启动仅为限定证据。真实 picker/grant、声音/seek/后台/重启、全样式像素与所有界面框线仍待验证；在线歌词、解密、封面、原件 GC/protected 和完整 Flutter/Windows 对齐 **OPEN**。仅推送 `codex/ArkTsUI`，不并入主线，见 [v31 验证](../reports/ui-source/v31/validation.md)。

以下 v30 及更早段落均为历史记录；旧段落中的“当前”、设备状态和资格仅指其当轮范围。最新资格以上述 v31 及当前表为准。

2026-10-09 **v30 当前音乐界面检查点**：实际 Index 接入 MusicWorkbench、文件选择与完整原件导入、播放列表/持久选曲、播放/暂停/seek、排序/移除、离线歌词导入/全文弹层及歌词页脚。界面布局依据 Flutter 音乐面板和 little_tips 源码；外层沿用现有组件材质，默认页脚透明。恢复只读取、不创建播放器或自动播放。后台暂停保留原播放器/FD，返回不自动续播；附件媒体须先确认音乐实际暂停。Unknown 不阻止原播放器停音，原导入核对不生成新 ID；未保存全文绑定原曲目，已知部分缓存清理只重试同原对象。

最终实际 ETS/tool **1118/1118 PASS，0 fail/skip/cancel**（47 suite 文件、151 项输入前后一致，29391.5177ms）；完整 API26 **SUCCESS /17.975s**，34/34 tasks 执行，323 复制/366 仓库输入一致；**八音乐模块均在实际产品 entry graph 检查并 emit**，四项包内原生库核对 PASS。Rust/C++ 实现未变，283 项 native 来源和双 ABI 静态库精确复用 v29；本轮不新增 Rust 测试/构建资格。最终 HAP **31,413,203B**，SHA256 `FB81FEF187D11B09E6DEF56B4B20280E68EED4135BD61C260638ED015408BFD1`。

版本 **dev20/1000020**，包 unsigned/uninstalled，当前 HDC target 为空、模拟器进程未运行，设备验收 **NOT_RUN**。实际文件提供者/音频 codec/声音/seek/拖拽/全样式渲染、pre-begin 导入持久恢复、重启后部分清理残留、在线歌词/解密/封面/原件 GC/protected 与完整 Flutter/Windows parity 均 **OPEN**。交付仅 `codex/ArkTsUI`，不并入主线。详见 [v30 验证](../reports/ui-source/v30/validation.md)。

以下 v29 及更早内容保留为历史；各轮数字和“当前”只指其当轮范围。本轮资格以上述 v30 摘要、最新表和验证记录为准。

2026-10-09 **v29 历史音乐基础检查点**：实现独立持久曲库、标准本地原件的完整 length/hash FD 导入与导出、歌词读取/定位、持久选择/排序/退役，以及共享 Rust 的纯播放决策。新增实际 MusicLibrary、MusicFiles 和 MusicPlayback/PlatformMusicPlayer 基础，固定原请求与 Unknown 保留；Pending、retained 原件和 Ready 发布属于独立事务。**Index 音乐 UI 尚未接入**，不能据此称音乐产品闭环。

最终实际 ETS/tool **1021/1021 PASS，0 fail/skip/cancel**（43 suite 文件、143 项输入前后一致，32,783.3028ms）；Native default **200 library +3 binary PASS**、20 explicit ignored，音乐子集 8 PASS、13 个真实进程中断边界和实际 Store DTO 导出分别通过。新双 ABI release PASS 并采用，283 项 native 来源；ARM64 **58,110,214B /DD86DF95…**、x64 **56,515,718B /E9C66A49…**。最终完整 API26 **SUCCESS /30.098s**，34/34 tasks 执行，319 复制/392 仓库输入前后一致，四项包内原生库核对 PASS；最终 HAP **30,842,790B**，SHA256 `4C4292881291C769B3039E01F895BF75C6C526070DB063AB78224698743015E1`。

版本保持 **dev19/1000019**。独立 Music SDK probe **SUCCESS /23.545s**，四音乐模块实际严格检查并 emit；final 产品 entry graph 未引用这四模块，probe 不作为音乐 UI 或设备运行资格。本轮包 unsigned/uninstalled，设备验收 **NOT_RUN**；实际音频 codec/声音、在线歌词、解密、封面、原件 GC、protected 宿主与完整 Flutter/Windows parity 均 **OPEN**。交付分支仅 `codex/ArkTsUI`，不并入主线。详见 [v29 验证](../reports/ui-source/v29/validation.md)。

以下 v28 及更早历史叙述原样保留；其中数字和“当前”只指各自当轮范围。文末音乐/分发当前表按 v29 更新，本轮资格以以上摘要及验证记录为准。

2026-10-09 **v28 当前分支检查点**：多行待办的纯行格式检查或剩余额度计数失败后，可显式“重新检查”。已派发的格式请求保留原 old/new、剩余额度及固定 wire；计数失败则在同一 owner、revision 和完整 raw 边界内显式重算；失败行独立保留，另一行成功不会清除其错误。同一完整选区回声保留重试资格，实际选区变化仍撤销原重试；迟到结果不覆盖较新原始输入。

最终实际 ETS/tool **922/922 PASS，0 fail/skip/cancel**（36 suite 文件、126 项输入前后一致，30,246.7672ms）；独立四 suite **161/161 PASS**、22 项运行输入一致，属于上述全量范围，不重复累计。最终完整 API26 **SUCCESS /17.582s**，34/34 tasks 执行，315 复制/381 仓库输入前后一致，四项包内原生库核对 PASS。最终 HAP **30,281,859B**，SHA256 `FF9C81704042FF053C2BCE6214E5AD56EDAD4A3906B2D66B06D2E9E273A1A2B5`。Rust/C++ 源码未变，双 ABI `.a` 复用冻结 v27，279 项 native 来源重新核对；本轮未新增 Rust 构建或测试。

版本保持 **dev19/1000019**。v28 包 unsigned/uninstalled，设备验收 **NOT_RUN**；本轮对既有 API26/x64 上已安装 v27 的标题/正文准确可见输入仅为 **PASS_SCOPED**，业务保存与重启恢复 **NOT_RUN**，见 [限定设备记录](../reports/ui-source/v28/device/validation.md)。音乐仅完成只读源码复用审计，无音乐产品源。完整 Flutter/Windows 对齐仍 **OPEN**，仅交付 `codex/ArkTsUI`，不并入主线。详见 [v28 验证](../reports/ui-source/v28/validation.md)。

以下 v27 及更早内容完整保留为历史；其中验证数字和“当前”表述仅指各自当轮范围。本轮资格以以上 v28 摘要及其验证记录为准。

2026-10-09 **v27 历史分支集成检查点**：基于 `4724f01f`，普通卡片新增从真实当前完整 format2 和迁移 Origin 验证得出的 `content_kind`。实际 Index 重新编辑先读最新全文 source，以 `current_v2` 保存正文并保留 TaskId、完成状态、顺序、退役身份、分类/阶段、收藏及未知字段；合法 `v2` / `legacy` 来源均使用该正文模式，旧 own LF 不授予新基线。当前完整子草稿重启恢复已接原严格 Session、固定计划、实际 S2 父历史及当前 S3 writer，读取不提交业务，退役/关闭仍显式核对，原 wire 和 Unknown 独立保留。

完整实际 ETS/tool **903/903 PASS**（36 suite 文件、125 项实际输入前后一致），SDK 窄修后 Recovery 子集 **143/143 PASS**，Native **191 library +3 binary PASS**（17 条默认条件 ignored）。新双 ABI release **PASS 并采用**，279 项 native 来源，ARM64 **57,055,756B /5329F277…**、x64 **55,469,756B /EB390E7F…**。fresh retry1 完整 API26 **SUCCESS /28.199s**，34/34 tasks 执行，315 复制/378 仓库输入前后一致，四项包内原生库核对 PASS；最终 HAP **30,267,399B /059504B9…**。版本仍 **dev19/1000019**，包 unsigned/uninstalled，新设备验收 **NOT_RUN**，完整 Flutter/Windows 对齐 **OPEN**；仅交付 `codex/ArkTsUI`，不并入主线。首轮 SDK 失败与模型旧文案失败/drift 保留为历史，不混作最终资格。详见 [v27 验证](../reports/ui-source/v27/validation.md)。

以下完整保留各轮交付时的历史记录；旧段落的“当前”仅指其当轮范围。

2026-10-09 **v26 当前分支基础检查点**：增加按真实当前全文 source/CAS 编辑 V2 正文的 `current_v2`，保留实际 TaskId、完成状态、顺序、分类/阶段、收藏和未知字段；增加固定父草稿/退役历史只读读取与模型当前子 writer 恢复。原固定请求和 Unknown 不变。真实 Store DTO 检查补修可选空游标省略时的回执解析，以及退役历史确认后仍停留在 Unknown 的状态。

完整实际 ETS/tool **869/869 PASS**，Rust **187 library +3 binary PASS**（16 条默认条件 ignored；新两份 DTO 导出与7个实际崩溃边界单独通过）；双 ABI release 和最终完整 API26 **SUCCESS /27.403s**，未签名包 **30,198,963B /90C3171D…**。版本仍 **dev19/1000019**；只推送 `codex/ArkTsUI`，不并入主线。**本次新增 current-child 重启恢复/current_v2 重开尚未接入 Index，设备验收 NOT_RUN，完整 Flutter/Windows 对齐 OPEN**。详见 [v26 验证](../reports/ui-source/v26/validation.md)。以下保留各轮历史范围。

2026-10-09 **v25 历史分支检查点**：主页面保存已接入持久原请求的 prepare/issue/save/inspect 和只读发现/恢复入口；已确认业务后，准确 S1 关闭原草稿，完整较新 S2/S3 通过 typed business source0 子草稿接续，再条件退役父草稿。Unknown 保留固定原 wire，首次 prepare 明确未写入时只释放该提案，完整输入保留。重启后已计划步骤只读恢复 native 固定 literal，需显式核对，不生成另一套操作。

本轮完整实际 ETS/tool **857/857 PASS**，Rust **177 library +3 binary PASS**（13 条默认条件 ignored，文档检查单独顺序通过），新 **48 个实际 Store 崩溃边界 PASS**；fresh 双 ABI 和 API26 完整产品构建 **SUCCESS /15.363s**，未签名包 **30,173,833B /9590D87D…**。详细结果见 [v25 验证](../reports/ui-source/v25/validation.md)。**新 native / 新页面流程设备验收 NOT_RUN**；父草稿已缺失或子草稿已推进后的页面重启接续、关闭后卡片重开并继续全文 owned todos、元数据/TaskId 编辑后的完整对齐仍 OPEN。未将局部检查计作完整 Flutter/Windows 功能等价。版本保持 **dev19/1000019**，只推送 `codex/ArkTsUI`，不并入主线。以下记录保留各轮历史范围。

2026-10-07 **v24 历史分支检查点**：普通字段恢复选区先核焦点与 lease owner；待办初建控件用一次性初始化能力确认原始显示回声，避免其被误报为未完整捕获。冻结 Index `AFF77EB7…` / Todo `83B6C6A5…`。API26/x64 的独立 UI 候选 **29,107,139 字节 / B62DBD23…** 恢复公开 D 草稿，准确读回 `first 汉字 🧪 é.` 并显示 **13/1000**；随后“保留草稿”成功关闭编辑器、草稿数仍为3，业务提交数为0，两个阶段限定 **PASS**。该候选复用旧 v22 native，不包含新 intent 后端；见 [实际阶段证据](../reports/ui-source/v24/device-fixed/progress-clipboard.json)与 [安装身份](../reports/ui-source/v24/device-fixed/installation.json)。此前 96C0、3116 和诊断候选的失败或未知结果保留，不以本次限定通过覆盖。

本轮另冻结独立业务 intent journal 与 `EditorBusinessSession` 基础：prepare 保留完整原 Submission/publication 和 pins，issue CAS 持久生成实际 save/inspect literal，分 part 原样读回后才显式保存；Unknown 只核对或重试固定原 wire，prepared 可条件取消、issued 不可取消。首请求签发后晚 S2/owner 失效可显式只读恢复后结算原 S1，不消费 S2。原生库 **165 PASS /11 default ignored**、附件二进制 **3 PASS**，新24个真实 Store crash 向量及完整 DTO 导出已分别执行；ETS Session **30/30 PASS**，含真实 Store issued/closed 全五 part DTO，独立 API26 public-API 编译 **PASS /9.480s**。见 [native审计](../reports/ui-source/v24/editor-intent-native-audit.md)、[Session审计](../reports/ui-source/v24/editor-business-session-audit.md)和 [隔离SDK](../reports/ui-source/v24/session-sdk/sdk-audit.md)。阶段/元数据回执不证明业务提交，development proof 不是 protected handoff 资格。

**本轮完整实际 ETS 模型807/807 PASS、0 skipped（11837.3834ms）；271项native来源构建前后一致，新ARM64/x64 release采用分别为56,517,238字节/E416EA7F…及54,925,386字节/A99CF367…。完整API26产品构建SUCCESS /13.893s，34任务fresh、313项完整复制、364项仓库输入构建前后字节一致，4项包内.so核对PASS；最终未签名HAP为29,381,667字节/F6EEEAE2D2175A7EA54DCEF582EA1BD5D15E324D48E65583B752775B4EC8925C，未安装。** 首轮隔离副本漏hvigor配置、13ms/0任务失败的日志和清单保留；仅补完整验证副本后在新retry1构建成功，生产源码未改。见 [v24统一验证](../reports/ui-source/v24/validation.md)。 新 Session 尚未接 Index 保存/恢复入口；业务 source0 子草稿交接、`saved_exact` 关闭、详情变更后重新编辑、新 native 设备运行及完整输入/保存/重启闭环仍 **OPEN**。SDK 或旧 native UI 候选不能代替这些资格。版本保持 **dev19/1000019**，只推送 `codex/ArkTsUI`、不并入主线；完整 Flutter/Windows 对齐仍 **OPEN**。以下 v23/v22 及更早段落保留各轮历史事实。

2026-10-07 **v23 历史状态**：待办恢复回调分类和完整 props 快照门禁已实现，755 模型与最终 API26 构建通过。最终 `935E1B2E…` 包未安装；首个 `3116FBB8…` 候选恢复仍 FAILED_OR_UNKNOWN，keep 未执行。Rust 复用未变的 v22 archives，业务接续仅新增候选设计，完整目标 OPEN。见 [v23 验证](../reports/ui-source/v23/validation.md)。下文 v22 及更早段落均为各轮历史范围。

2026-10-07 v22 历史增量：恢复标志 `draftRestoreInput` 与 lease `mountedOwner` 改为响应式状态，owner 挂载前不构建输入控件，解除恢复后的 Add 禁用。另实现严格 `editor_save` / `editor_commit_inspect`、单次事务 `continued_todos` 和独立 ETS 协调器；原 wire/publication/历史 Card 完整绑定、Unknown 同请求、恒定 root 与 latest baseline 已有有界验证。**新业务基础尚未接 Index，source0 子草稿交接/准确保存后全流程仍未实现，完整目标 OPEN**。本轮见 [v22验证](../reports/ui-source/v22/validation.md)，[v21界面验证](../reports/ui-source/v21/validation.md)与更早报告保留当轮事实。

v22 当轮设备为独立 UI 候选 **96C0AB68… /28,799,011字节**，只含 f9 加两项状态修复并复用旧 b486 native；不含新业务后端。API26/x64 公开 D 恢复及Add空行限定 PASS；首次准确输入 **FAILED_OR_UNKNOWN**（capture字段undefined、Back退出），后来独立恢复 **PASS**并读回`first 汉字 🧪 é.`。随后保留关闭仍 **FAILED_OR_UNKNOWN**，未完整捕获事件导致清理停止，编辑器仍打开、草稿保留；不填写完整关闭/业务保存闭环PASS。最终新产品 **742模型/fresh双ABI/HAP9.653s/29,101,587字节/41688FDA…**通过，尚未安装，不能由此UI-only候选代替。历史段落和报告保留各轮当时事实。

基线：用户指定主任务的 `build/io-safety-refactor` 实际工作树，test.54 + 未提交增量，2026-09-23。本表是迁移状态，不是主任务整体完成声明；其上游报告尚未关闭的资格项，在 HMOS 同样不能填写完成。

2026-10-07 dev.19：字段按真实 Flutter `characters 1.4.1 / Unicode 16.0.0` 的 grapheme 规则计数，标题/传入待办字段/假设/结论/正文上限分别为 **60/1000/5000/10000/20000**。当前UI的待办字段仅为待添加单条输入，未复现Flutter全部已有行与待添加行的聚合1000和行间选区模型。粘贴先异步检查选区替换后的完整未来文字，再导入原件；确认 pin 后用实际资产引用重检，失败保留已确认附件。移除编辑控件的 UTF-16 `maxLength`，显示异步计数，超限完整输入保留；raw journal/IME 沿用既有结构与字节预算，业务保存和粘贴拒绝活跃 composing 或超限。待办重命名成功回执仅在原 owner、epoch 和完整输入一致且无 composition 时关闭编辑器，迟到候选继续保留。真实 Flutter 的 **1,198 组完整对照 PASS**，完整实际 ETS 模型 **535/535 PASS**，Rust **106 PASS**，三项默认条件 ignored 已单独 fresh 比较通过。最终 **0.1.0-hmos-dev.19 /1000019** 的 API26 未签名 debug HAP **SUCCESS /11.302s**，**28,164,478 字节**，SHA-256 `F7A913980CF3213536820727A677EEC04EA169FE2B65CE16E305F352D14BE4EC`；见 [dev.19 验证记录](../reports/ui-source/v19/validation.md)。**dev.19/dev.18 均未安装，当前设备仍 dev.17，新包设备验收 NOT_RUN**。完整 Windows/Flutter 对齐目标仍 **OPEN**。

dev.19 已改正旧 dev.18 字段按 UTF-16 计数的误限，并将待添加单条待办输入从500提高到1000；Flutter多行待办聚合和行间选区模型仍未齐。富转换输出也按 Unicode16 grapheme 检查。完整 worker/转换输出/序列化及共享业务字节预算仍独立生效，不保证 20,000 grapheme 一定可保存。直接输入保留超限，与实际 Flutter 默认 formatter 的自动截短行为存在明确差异；系统 IME、选区 affinity 和全篇连续选择仍未齐。独立 API26 双指测试工具已构建 main/test HAP，10 项工具模型通过，但未安装、未注入实际设备手势；不能计作图片手势验收，见 [字段审计](../reports/ui-source/v19/editor-field-policy-source-audit.md)与 [双指测试工具审计](../reports/ui-source/v19/image-multipointer-tester-audit.md)。

2026-10-07 dev.18 历史交付：剪贴板来源按真实 Flutter UTF-16 单元限制分档，修复中文/emoji 被旧 2 MiB 字节上限误拒，以及系统 Unicode RTF string 无编码标记导致的 ANSI 误读；图片基础手势修复焦点、边界、识别器接管和旧事件身份。最终 **0.1.0-hmos-dev.18 / 1000018**，完整实际 ETS 模型 **464/464 PASS**，Rust 主机 **98 PASS**，两项条件实际 Flutter 对照单独通过，ARM64/x64 原生重新构建。API 26 未签名 debug HAP **SUCCESS / 6.782 s**，**27,866,016 字节**，SHA-256 `910F3069B7979E5F8C6CF9E7DC770DF6E342725D493798DDE38F317524DB7DE2`。本轮为源码、模型与构建分支交付；**dev.18 未安装，设备验收 NOT_RUN**，设备仍为 dev.17。见 [dev.18 验证记录](../reports/ui-source/v18/validation.md)。完整 Windows/Flutter 对齐目标仍 **OPEN**。

dev.18 来源上限为 plain/HTML/XML **2 Mi UTF-16 单元**、RTF **8 Mi**，分别使用 **6,291,459 / 25,165,827 bytes** 包络；RTF 8 Mi 只对齐 Flutter 可达的 **无插件本地分支**，正式 RustStudioPlugin 仍统一 2 Mi 单元且插件请求 64 KiB，无异常 fallback。系统 Unicode RTF string 保存为确定性 **UTF-8+BOM serialization**，不声称原始 document bytes；ArrayBuffer 原件逐字节保留。孤立 surrogate 在编码前拒绝，合法 emoji/有意 U+FFFD 在读取层保留；native RTF 输出仍保守拒绝 U+FFFD，严格损坏编码/NUL/不支持 RTF 与 Flutter 宽松解码有差异。64 MiB/20 槽/sidecar 与草稿 pin 预算未放宽；该轮字段 grapheme 误限和待添加单条500限制已由dev.19改进；Flutter多行待办总量模型仍未齐，Flutter 200 MiB 附件容量仍未对齐。

2026-10-07 dev.17 历史交付：接入授权 PasteButton 的系统剪贴板快照，按实际提供的 plain/HTML/RTF/Spreadsheet XML、原始二进制图片/文件和 PixelMap 准备原件，复用 durable import/pin；HTML 内嵌图片仅在确认 pin 后替换为持久资产引用。一次性来源绑定剪贴板 changeCount 和编辑目标，URI 不进入文件选择器授权表、不持久保存或跨读取复用；先完整检查正文、槽位和预算，再逐项确认，未知导入保留原请求。原件、转换、图片提取和冻结选区插入已有源码与模型覆盖；**真实系统富内容粘贴、Office 提供者及保存/重启/导出闭环 NOT_RUN**。最终版本 **0.1.0-hmos-dev.17 / 1000017**，完整实际 ETS 模型 **402/402 PASS**，API 26 未签名 debug HAP 构建 **PASS / 9.467 s**；包 **27,815,034 字节**，SHA-256 `D9DECC46BB0E953BB56A4CDC5DBBB71D0B863E6380C273CC677B73C36689C03F`。301 项构建输入 disk 核对 PASS，staged 核对以最终日志为准，见 [dev.17 验证记录](../reports/ui-source/v17/validation.md)。完整 Windows/Flutter 对齐仍 **OPEN**。

dev.17 交付时的容量差距（来源字节限制已由 dev.18 改进）：原生转换上限为 2 MiB 原件字节，Flutter 来源上限按 2 Mi UTF-16 单元计；较大富格式原件可在附件预算内保留，但转换失败须明确提示。系统快照最多 20 条记录，展开图片/原件仍共用剩余 20 个 spool 槽和含 sidecar 的 64 MiB 预算，不能据此宣称 Flutter 200 MiB 附件容量等价。该轮字段UTF-16计数和待添加单条500限制已由dev.19改进，Flutter多行待办聚合/行间选区仍未齐；直接输入控件、IME、全篇连续选择、生产捕获证据链及 HUKS 保护仍未补齐。

2026-10-07 dev.16 历史交付源码 `0.1.0-hmos-dev.16` / `1000016`：修复实际 dev.15 中心单击无法显示媒体控件的问题，隐藏控件阻止整个子树命中，手势/控件节点按原预览令牌重建。实际 ETS 模型 **303/303** 与 API 26 HAP 构建通过；最终未签名包 SHA-256 `A971227AC2D39730C2228972B513DBAAB4049E1C9E9AAB49397517BFB0208C7C`，24,857,891 字节。新包安装和版本读回通过，恢复同一公开媒体草稿的 WAV/MP4 两个 pin；WAV 原生准备两次为 0:00/0:12、无自动播放，中心单击后控件实际可见的 PNG 已复核，播放从0:01推进至0:03、暂停后两次0:06通过。首次全屏实际进入横屏，驱动裁剪断言停止使阶段为 **FAILED_OR_UNKNOWN**，只读横屏状态核对通过；首次Back驱动在动作前停止，修正驱动后fresh Back恢复竖屏/正常系统栏及同0:06预览、关闭回同编辑器两份原附件ID/名称通过，PNG已复核。本次按用户要求收束为媒体点击修复分支交付；seek/全屏手势、视频/系统预览和多选/空标题新设备闭环未跑，不据旧包结果填写通过。见 [dev.16 验证记录](../reports/ui-source/v16/validation.md)，完整目标仍 **OPEN**。

dev.16 后续媒体观察单独记录：同一已安装 `A97122…` 包的 MP4 0:00/0:12 准备且无自动播放、播放时间推进、暂停稳定、横屏全屏、左右双击 ±10 秒/水平拖动、普通进度拖动和 Back 返回竖屏已有真实限定 PASS。初次 Back 驱动错误仍保留；Home 尝试后仍在应用内，后台生命周期为 **NOT_QUALIFIED**。这些结果不证明 dev.17 设备运行，也不证明真实音频输出、完整格式矩阵或系统文件预览，见 [后续限定验证](../reports/ui-source/v16/follow-up-validation.md)。

dev.15 历史源码交付 `0.1.0-hmos-dev.15` / `1000015`：文件选择器按剩余资产/完整暂存记录额度多选、单批最多 20 个，全部 URI 按顺序使用独立操作身份导入；原有 spool/request journal/draft pin 状态机继续负责每项确认和 Unknown。确认成功后仅填仍为空白的标题，与 pin 同次保存；清理等待后再次核对原编辑器，加入附件绑定原 card/draft，编辑器更替清空旧进度。媒体增加控件显隐/3 秒隐藏/交互保持/300 ms 过渡、全屏水平拖动和左右双击 ±10 秒及累计反馈，旧令牌和计时器不能操作新媒体。实际 ETS 模型 **303/303** 与 API 26 HAP 构建通过；最终未签名包 SHA-256 `7347C8A8E2136D33A888BDD606766D788A6729633D7449A4BBA16F9CF8624A4B`，24,856,916 字节。交付时 **dev.15 设备验收 NOT_RUN**。该轮在旧 dev.14 / `43E402…` 包上完成 WAV 准备/无自动播放/播放暂停/进度/全屏返回/关闭基线，视频仅导入成功、播放未跑，PDF未跑；这些不证明 dev.15 多选或新控件实际运行。后续实际 dev.15 的单击缺陷另存 [device-current](../reports/ui-source/v15/device-current)，不追改原 [dev.15 验证记录](../reports/ui-source/v15/validation.md)。

2026-10-07 dev.14 源码接入附件音视频 AVPlayer/XComponent、无自动播放、播放/暂停、进度与时长、后台暂停及原生全屏窗口恢复。普通文件接入 PreviewKit 系统预览，准确绑定原业务修订或草稿 pin，窗口关闭后仍保留文件，由用户显式结束查看再清理；未知系统派发结果不重放。全屏恢复和播放器释放失败分别保留原状态供显式重试。该轮版本 `0.1.0-hmos-dev.14` / `1000014`；实际 ArkTS 模型 **226 项**和 API 26 HAP 构建通过，最终包已在既有 x64 模拟器安装并恢复同一公开文字草稿。音频选择在 Download 浏览后返回应用、未找到精确测试文件，未选中附件，驱动断言终止；复查同一草稿原文/零附件仍保留，业务未发布。不据此推断确定的选择器缺陷；原生解码、seek/全屏、音频输出及 PreviewKit 可读内容仍 **NOT_RUN**。Rust/原生实现本轮未变，旧 72 项 Rust 结果不计为本轮新跑。完整控制手势及任意文件默认应用打开仍未取得等价资格，见 [dev.14 验证记录](../reports/ui-source/v14/validation.md)、[媒体平台审计](../reports/ui-source/v14/platform-media-audit.md)及 [文件打开审计](../reports/ui-source/v14/platform-open-audit.md)。

2026-10-07 dev.13 补齐按当前附件解析的 Markdown 图片、读取/解码状态、图片缩放/平移/复位及编辑器附件行导出。Rust 主机 72 项、实际 ArkTS 模型 163 项和 API 26 HAP 构建通过；既有 x64 Pura X View2 实际显示中文名称引用的图片，按钮 125%/100% 复位与编辑器 pin 导出逐字节一致通过。测试卡保存后的表格图片、缺失/远程提示和重启无新增草稿通过；中断查询按已保存卡身份核对，没有重复保存。移除图片后保存前即显示缺失提示，显式保存/重启保持同一卡身份、原始 Markdown 不变、零附件且无剩余 raw journal。损坏图片实际解码、双指/平移手势和 GIF 动画仍待验收；双架构原生库复用 dev.12 字节，不是本轮新 ARM64 构建证据。完整范围见 [dev.13 验证记录](../reports/ui-source/v13/validation.md)。持续追平目标仍开放。

2026-10-05 dev.12 已实现文件选择器附件、原 durable import/schema、私有 journal/pin、按修订导出及图片/GIF 预览。最终Rust主机72项、实际ArkTS模型119项通过；另外完成x64原生附件/FD与实际选择器、恢复/预览、保存/导出、取消/单引用移除验证。各项按主机、原生runner及实际UI分开记录，不扩大为生产或真机资格。见 [dev.12 验证记录](../reports/ui-source/v12/validation.md)与 [附件主机验证](../reports/ui-source/v12/attachment-host-review.md)。

| 功能块 | 现有来源 | 本次 HMOS 状态 / 验证边界 |
|---|---|---|
| Protobuf/LZ4、完整记录/未知字段、SQLite 事务、CAS、原操作查询 | `core` | 原样快照并编译 ARM64/x64；设备侧自检覆盖建卡、重启、幂等和 CAS；不是全核心平台回归 |
| 卡片 V2、类别/阶段、收藏、删除与限时撤销 | `plugins/workbench/cards_v2.rs` | 直接复用。Windows 共享核心 5 项专项测试通过，设备已验证建卡与保存。v112 接入工作台删除提示与 8 秒撤销。 |
| TaskId 待办、同名独立、历史歧义 | `plugins/workbench/tasks_v2.rs`，Flutter `versioned_task_panel.dart` | v60 在卡片详情接入新增、改名、菜单和拖动排序、按原身份移除及批量完成和阶段事务。窄屏验证两条同名任务、移除后保留另一条及重启状态。保留 v33 对 completion=2 的两向明确决定。回执异常时保留同一 TaskId、卡片修订和原请求。[v60 验证](../reports/ui-source/v60/validation.md) · [v33 验证](../reports/ui-source/v33/validation.md) |
| 字段字数、完整选区粘贴与业务准入 | Flutter `main.dart` / `tip_list_editor.dart` / `characters 1.4.1`，`editor_field.rs` / `editor_input.rs` | Unicode16/Windows formatter原真实对照保持，Index新卡多行1000/100行及一次create真实TaskId保持。v24 AFF普通字段焦点门禁与83B一次性初建回声能力修复已冻；B62旧native UI候选恢复`first 汉字 🧪 é.`并显示13/1000、keep关闭各限定PASS，业务提交0。新的文字/IME、多行编辑、业务保存/重启全闭环未由该流程验收；SDK实时输入、全篇连续选择与既有V2全文编辑仍OPEN，见 [实际阶段](../reports/ui-source/v24/device-fixed/progress-clipboard.json) |
| 搜索和查询 | Flutter `loadVersioned`、`searchField`、`collectionHeader`、`cardSortMenu`，Rust `query_v2` / `query_plan_v2` | v64 工作台分页与原快照游标共用，查询按批读取。普通变更回传一张完整卡片，编辑器回读指定卡片。回收站继续使用独立搜索与恢复。开发库上限为 10,000 张，完整大库性能和正式宿主待验证。[v64 验证](../reports/ui-source/v64/validation.md) · [v63 搜索交互](../reports/ui-source/v63/validation.md) |
| 阅读详情、卡片菜单、每页手动排序 | Flutter `openIdea` / `component_menus` / `card_order_preferences` / `hold_reorder` | v61 补齐工作台卡片的插入线和边缘滚动，沿用触屏拖动柄。五页的自定义顺序独立保存，筛选时保留隐藏卡片的槽位。v42 接通右键和键盘菜单。Markdown 阅读、待办和草稿编辑沿用原入口。[v61 验证](../reports/ui-source/v61/validation.md) · [v42 验证](../reports/ui-source/v42/validation.md) |
| Codex 卡片助手 | Flutter `pages/codex_cards.dart`、`plugins/codex_*` 与 Rust `plugins/codex_assist` | v134 支持在原卡草稿中审阅拆解建议。v133 支持滚动浏览全部可引用卡片，并读取点选卡片的当前版本。v125 为扫描页接入系统文字识别，真机识别待验。v115 在缺少 PDFKit 的设备上读取 PDF 页和文字层。v114 补齐附件分段和图片传送。v113 接入侧栏与窄屏弹层、获批 API、正文引用、本地会话、流式回答及草稿审阅。Windows 桌面登录和原生订阅会话仍待适配。[v134 验证](../reports/ui-source/v134/validation.md) · [v133 验证](../reports/ui-source/v133/validation.md) · [v125 验证](../reports/ui-source/v125/validation.md) · [v115 验证](../reports/ui-source/v115/validation.md) · [v114 验证](../reports/ui-source/v114/validation.md) · [v113 验证](../reports/ui-source/v113/validation.md) |
| 卡片附件摘要和收藏缩略图 | Flutter `ideaCard`、`attachmentHint`、`TrackCover` | v62 以首个附件名生成摘要，按原附件顺序找第一张图片或 GIF 作收藏缩略图。只为可见收藏卡片请求原件，通过现有 Rust 附件读取和临时预览释放。纯文本和其他文件使用各自的图标。[v62 验证](../reports/ui-source/v62/validation.md) |
| ArkUI 原生节点 | 新 `entry/src/main/cpp/bridge.cpp` | 实际 NativeNode Column/Text 外观预览，NodeContent 挂载和销毁；编辑控件/导航为 ArkTS，非全 NDK UI |
| ArkTS ↔ Rust | 新 N-API async work + Rust C ABI | 异步执行、串行准入、长度/UTF-8 校验、配对释放；不是 IPC 隔离或插件授权通道 |
| 正式工作台宿主 | `workbench_host` | 已检查 API 与平台边界；未整体复制/接入，非 Windows 开库仍拒绝；新适配器不能冒充其内容/任务证据链 |
| 密钥、身份固定、审计封存、库管理、备份/恢复 | `audit` + `workbench_host/storage.rs`，Flutter `protection_backup.dart` 和 `workbench_recovery.dart` | v126 接入 HUKS 密钥保护、单库写入租约和审计封存。v127 接入本机快照与保护文件备份。v128 支持应用私有库列表和启动选库。v129 支持从 Windows 快照迁移已保存的工作台卡片及原件。v130 加入活动编辑草稿及其附件。v131 按备份和恢复任务组织操作，说明不同备份的恢复条件。v162 支持迁入停用及已归档的草稿历史。跨设备恢复原签名身份与 Windows 其他宿主状态的迁移待跟进。[v128 验证](../reports/ui-source/v128/validation.md) · [v129 验证](../reports/ui-source/v129/validation.md) · [v130 验证](../reports/ui-source/v130/validation.md) · [v131 验证](../reports/ui-source/v131/validation.md) · [v162 验证](../reports/ui-source/v162/validation.md) |
| 宿主持久草稿、S1/S2、附件导入暂存与恢复 | 原 editor_draft 模型，独立 development fork/intent/business handoff | v25 原请求保存/typed incoming15-outgoing16 source0 handoff 保留；v27 Index 已接原严格 Session 的固定计划、实际 S2 父历史和完整当前 S3 writer 重启恢复，父缺失/退役不构造 active parent，先确认当前子再显式核原退役/关闭。原 wire/Unknown、rawfork13/14、pins及16活动/256累计/64MiB预算不放宽。新 native 设备、protected S1/S2、未交付 SDK 事件保全和跨独立进程全局配额原子性仍 OPEN，见 [v27 验证](../reports/ui-source/v27/validation.md) |
| 严格业务保存、历史检查与当前 V2 正文/own 接续 | editor_business / editor_intent / editor_handoff，ETS Business/Session/Handoff/Recovery，复用真实 Core Store/transaction | v25 完整 publication/prepare/issue/save/inspect、准确 S1 close 与 S2/S3 child 保留；v27 已接固定原 Session 当前完整子 writer 恢复，以及关闭后或元数据/TaskId 变更后的最新完整 source current_v2 正文重新编辑，保真实任务/状态/顺序/退役身份/元数据 bytes，不把旧 own LF 授为新基线。Unknown 保固定 wire，known commit 不因坏 DTO/刷新失败清除，计划/退役/close 各自独立。全篇 LF 任务编辑语义、protected 资格与新设备闭环仍 OPEN，见 [v27 验证](../reports/ui-source/v27/validation.md) |
| 附件原件、文件选择器、媒体预览/导出 | `core/attachment`、原 `editor_draft_staging.rs`，Flutter `attachments/*` | 保留 dev.12 exact URI/native FD/SHA256、durable import/pin/一致性保存/按修订导出，dev.13 图片与内嵌图/行导出。dev.15 多选按顺序逐项确认，最多 20 个且不超已有资产和完整暂存记录的剩余位置；空标题仅在成功导入后补确认文件名，取消/失败/Unknown/owner或世代变化停止后续且保留原请求。媒体保留 dev.14 无自动播放/后台暂停/释放顺序/原窗口恢复，dev.15 补控件显隐、全屏水平 seek 与左右双击 ±10 秒；dev.16 修复隐藏子树命中和令牌更替后的手势/控件节点身份。v111 普通附件点按交给系统默认应用，也可从单独入口进入 PreviewKit。显式结束查看后清理副本，未知派发保留原副本。准备/pin 64 MiB 未放宽；一个媒体对话框和一个系统预览各 200 MiB，内嵌图 8 个/64 MiB。dev.16 303 项模型/HAP通过，安装/同草稿两pin恢复、WAV 0:00/0:12无自动播放与单击显示已有实际证据；播放时间推进和暂停后0:06稳定通过；首次全屏阶段FAILED_OR_UNKNOWN，横屏当前状态只读核对、fresh Back恢复竖屏和正常系统栏、关闭回原两附件编辑器通过，初次Back驱动为preaction FAILED。dev.16 交付时多选/空标题、全屏手势、视频播放/PDF/真实音频输出未取得资格；后续 MP4 的准备/播放暂停/横屏/seek/Back 限定 PASS 单列于 follow-up-validation，后台仍 NOT_QUALIFIED。dev.17 未新增设备验收。旧 dev.14 WAV 基线单列。完整格式、普通文本以外的默认应用打开、图片双指/损坏/GIF、拒权/空间耗尽仍待验收或补齐。纵向音量/亮度需当前 Flutter 参照未传的回调，不是已默认启用的目标 |
| Wasm 插件解释器与包管理 | `plugin_runtime`、`sdk/rust`、`core/plugin_package`、`core/ui` | v108 接入服务出站资源目录与 HTTP 宿主调用。v106 运行获批插件的入站服务并保存可查询的结果。v101 接入获批文件夹的直属变化观察。v100 接入插件内容的创建、编辑、读取和回执查询。v99 运行获批插件的直属目录条目读取。v98 接入选中文件读取与校验。v97 接入已批准端点的 API 请求头凭据。v96 接入 HTTP 任务的 SSE 实时预览。v95 运行已批准端点上的单次 HTTP 任务。v94 导入并配置 I/O 插件权限与出站端点。v93 接入先核对再提交的插件正文编辑。v92 接入卡片摘要、改名、操作查询、内容与附件的分段读取。文件变更待迁移。[v108 验证](../reports/ui-source/v108/validation.md) · [v101 验证](../reports/ui-source/v101/validation.md) |
| HTTP/服务/TLS/凭据 | `network_node`、`workbench_host/*control`、`io_tasks` | 已接入批准端点、单次 HTTP 转发、TLS 信任根、SSE 预览、HUKS 请求头凭据与 OAuth 账号。v106 接入有限期服务运行、认证监听、原请求结果查询与所选 PEM 的入站 TLS。v108 可绑定已批准的出站端点并保存派发和结果记录。v109 可保存、选择、替换及停用受保护的入站 TLS 身份。v110 在 x86_64 模拟器上验证带 API 凭据的 HTTPS 出站及同设备非回环 TLS 入站。跨设备局域网、真实 OAuth 公网服务和 ARM64 真机仍待验证。[v110 验证](../reports/ui-source/v110/validation.md) · [v109 验证](../reports/ui-source/v109/validation.md) |
| 捕获/转换、富文本、表格/RTF | 原 capture 转换块，Flutter `clipboard_import.dart` / `office_clipboard.dart` / `rich_content.dart` | 保留dev.17授权快照/原件/内嵌图与dev.18来源分档、完整SHA和RTF string UTF8+BOM serialization。dev.19完整输出改为Unicode16 grapheme≤20000，回执绑定完整UTF-16/UTF-8长度和版本，无旧回执fallback；converter/output JSON各512KiB仍独立生效。正式Flutter插件RTF仍2Mi+64KiB且无异常fallback，严格坏编码/RTF U+FFFD、DOCX/XLSX/OLE包转换与捕获票据资格未等价；64MiB/20槽/sidecar不放宽。旧dev.18条件对照本轮在final Rust fresh重跑，真实系统富格式/Office提供者/原件图片持久闭环NOT_RUN，见 [dev.19字段审计](../reports/ui-source/v19/editor-field-policy-source-audit.md)与 [dev.18来源审计](../reports/ui-source/v18/clipboard-capacity-audit.md) |
| 歌词/媒体与格式解密 | Flutter `music_panel`、`music_context_menu`、`lyrics_dialog`、`track_metadata_native`、`music_controller` 和 Rust 独立曲库 | v59 对齐曲目菜单与进度条，实测 MP3 和 FLAC 播放、下一首、暂停跳转及定时歌词。v58 导入用户选取的同名 LRC，并在恢复原导入时沿用该歌词。v57 恢复歌曲封面。v56 接通在线歌词搜索和自动补全。v55 读取音频标签和内嵌歌词。v35 验证 WAV 升级、跳转与后台暂停。按目录授权查找同名 LRC、格式解密、原件 GC 和 protected 宿主仍待对齐。[v59 验证](../reports/ui-source/v59/validation.md) · [v58 验证](../reports/ui-source/v58/validation.md) · [v57 验证](../reports/ui-source/v57/validation.md) · [v56 验证](../reports/ui-source/v56/validation.md) · [v35 验证](../reports/ui-source/v35/validation.md) |
| 语言、字体、主题、玻璃效果、稳定瀑布流 | Flutter `morrow_i18n`、`lib/fonts`、`lib/media/texture_*`、layout/shaders 和 Windows Rust `ui_preferences.rs` | v116 支持跟随系统、九种明确语言和随语言更新的草稿、删除及外观文案。v40 接通本地与网络 GIF 播放控制。v39 接通网络背景，v38 实测背景视频声音和随身听交接，v34 实测字体导入与恢复。其余页面动态文案、全页面字体和宽屏仍待逐项验收。[v116 验证](../reports/ui-source/v116/validation.md) · [v40 验证](../reports/ui-source/v40/validation.md) |
| 外观偏好读取、完整保存与未知结果 | actual Index、AppearancePreferences、ArkData Preferences；Flutter storageReadFailed与原Rust未知字段合同 | v33实际Index接studio-appearance/appearance-v1。正向has确认缺失；坏/空/非string或读取失败禁写；完整候选与confirmed current分开，未知JSON值literal保留。原raw preflight→put→flush→exact readback，同namespace跨页live屏障；终止Unknown必须显式recover，不put/default/replay，再单独save。61模型/32真实Index及独立6交接向量限定PASS，最终全量含本项。不是跨进程CAS或崩溃journal，真实ArkData/设备重启/断电NOT_RUN |
| 七种风格、立体深度、组件材质跟随 | Flutter `appearance.dart`、`liquid_glass.dart`、`component_material_page.dart` | v49 验证默认、纯色和透明画布的液体玻璃表现及宽屏概览环形插图。v48 验证指针边光和草稿弹层底色。v36 补齐三个样式的亮侧阴影。其他样式、深色、背景折射和全部页面框线仍待逐页验收。[v49 验证](../reports/ui-source/v49/validation.md) · [v48 验证](../reports/ui-source/v48/validation.md) · [v36 验证](../reports/ui-source/v36/validation.md) |
| 玻璃阴影裁剪 | Flutter `SurfacePaintBoundary` 和 `_OuterGlassShadowPainter` | v53 将阴影限制在面板外 6 vp，保留原轮廓。宽屏六个分区与窄屏概览、设置和详情完成模拟器对照。[v53 验证](../reports/ui-source/v53/validation.md) |
| 材质切换与边线 | Flutter `GlassMaterialTween`、`Glass`、`LiquidRimPainter` | v132 共同过渡底色、模糊、普通边线和液体边光，跨模式反向切换从当前帧接续。双模拟器复测稳定状态的概览、详情、草稿和各分区上沿。[v132 验证](../reports/ui-source/v132/validation.md) |
| 材质过渡 | Flutter `GlassMaterialTween` | v54 插值颜色、模糊和光边，快速切回沿用当前画面。两台 API26 x86_64 模拟器的系统沉浸材质探测均返回不支持。[v54 验证](../reports/ui-source/v54/validation.md) |
| 工作区布局与位置 | Flutter `workspace_viewport.dart` / `stable_masonry_grid.dart` / `render_stable_masonry_grid.dart` | dev.7 改为原生 LazyVWaterFlowLayout + LazyForEach；页面/卡片身份稳定，修订内容和移动位置分别失效，保留 16 张交错记录验证。dev.8 最终包新增 440/744 vp 单/双列、四卡间距/排序/遍历与查询修订刷新；dev.6 保留 880/1488 vp 面板与五页位置恢复证据。完整主题、键盘/动画及内存/帧时资格仍未完成 |
| 工作台双侧面板 | Flutter `CollapsiblePanel` 和 `navigationBody` | v47 复用 760/1050 vp 分界、192/234 vp 侧栏占位、276 vp 外观栏占位。收放后恢复外观栏滚动，重启保留两个开关。1107 vp 验证实际布局。[v47 验证](../reports/ui-source/v47/validation.md) |
| 工作台快捷键 | Flutter `main.dart` 的 `CallbackShortcuts`、菜单弹层与新建编辑器标题焦点 | v146 在 API 26 宽窄模拟器验证分区、排序和卡片工作流的菜单优先级。Enter、Shift+F10、右键和 Esc 均有实际菜单回执。v41 验证搜索聚焦、新建标题焦点及设置返回。物理键鼠和 ARM64 真机待验证。[v146 验证](../reports/ui-source/v146/validation.md) · [v41 验证](../reports/ui-source/v41/validation.md) |
| 组件和卡片菜单 | Flutter `lib/component_context_menu.dart`、`lib/pages/component_menus.dart` 和 `ComponentMaterialPage` | v42 接通组件和卡片的右键及键盘入口。材质编辑返回调用页面。v46 增加侧栏提示的独立设置入口。[v42 验证](../reports/ui-source/v42/validation.md) · [v46 验证](../reports/ui-source/v46/validation.md) |
| 提示与小事清单 | Flutter `RotatingTip`、`TipListEditor`、`TipPreferences` | v46 对齐默认提示、14 秒换句、歌词优先级、编辑和恢复默认。小事改名与移动沿用同一条目 ID，确认后写入外观偏好。[v46 验证](../reports/ui-source/v46/validation.md) |
| 分区摘要 | Flutter `WorkbenchV1.summaryComponentId` 和 `pageIntroBody` | v45 使用 Flutter 的四个持久化标识，并为 HMOS 回收站分配独立标识。材质、边缘尺寸及菜单按分区使用同一标识。收藏显示记录和附件两项计数。[v45 验证](../reports/ui-source/v45/validation.md) |
| 快捷记录 | Flutter `quickCaptureBody`、`saveQuickNote` 和工作台创建 | v43 直接保存已提交的标题，带入默认正文、分区状态及收藏。复用完整草稿确认、原请求和已确认保存后的精确关闭。HMOS 开发库仍使用 60 字素标题规则。[v43 验证](../reports/ui-source/v43/validation.md) |
| 画布过渡与正文边线 | Flutter `SettingsPageTransition`、`SettingsSurface`、`StudioScrollBehavior` 及 `_bodyEditor` | v44 设置与工作台在共享画布上依次淡出和淡入，各自保留滚动位置。移除正文内框并隐藏文本区、Markdown 表格、曲单和歌词的滚动条。440 vp 下完成正文同位置像素对照。[v44 验证](../reports/ui-source/v44/validation.md) |
| 外观及材质滑块 | Flutter `AnimatedSliderStyle`、`StyleDepthSlider`、`ComponentMaterialPage` 和 `ColorCompassDialog` | v52 共用七种轨道及滑块形状。立体深度每次调整 2 个百分点，画布和组件模糊以 100 步覆盖完整范围。全局设置在手势结束后保存，组件材质在应用后保存。[v52 验证](../reports/ui-source/v52/validation.md) |
| 详情、编辑器和网络素材弹层 | Flutter `StudioDialog` 和 `showStudioDialog` | v51 使用 260 毫秒淡入淡出、从 96% 到 100% 的面板缩放，以及单独的遮罩曲线。v50 使用共用标题区、20 vp 外侧留白和跟随背景类型的遮罩。[v51 验证](../reports/ui-source/v51/validation.md) · [v50 验证](../reports/ui-source/v50/validation.md) |
| 图片基础手势 | Flutter `attachment_view.dart` / 实际安装 `InteractiveViewer` | dev.18修复焦点、单指/纯双指pan、pinch接管、tight边界与cancel/旧事件身份，30/30实际ETS/组件模型PASS；有效手势缩放1–2.5，按钮/双击复位为既有HMOS补充。dev.19新增独立API26真实PointerMatrix/injectMultiPointerAction测试工具，main/test HAP编译及10工具模型PASS，未安装、未执行设备手势；不增加生产手势或图片渲染资格。惯性/fling/scale-velocity未实现，GIF/损坏格式未验。见 [生产手势审计](../reports/ui-source/v18/image-gesture-source-audit.md)与 [工具审计](../reports/ui-source/v19/image-multipointer-tester-audit.md) |
| 编辑器文字与预览 | Flutter `main.dart::_bodyEditor` / `idea_markdown.dart` | CommonMark/准确修订pin、590vp分栏与内嵌图8个/64MiB保持；v27 Index 已接当前完整子恢复及关闭后最新 source 的 current_v2 重开，真实 CardView 分类 v2/legacy 均以当前 format2 全文编辑，LF todos 为空，保 TaskId/完成/顺序/退役身份/分类阶段收藏/未知字段；old own LF 不授新基线，active原Session接续独立。B62旧native恢复/keep不替代新保存闭环，真实新输入/IME/连续选区/富文本与设备验收仍 OPEN |
| 平台分发 | DevEco API26 | v33/dev23/1000023，只交付codex/ArkTsUI、不并main；发布前1291/1291模型、53测试文件/171输入一致；产品/SDK/HAP未变，API26 SUCCESS36.467s/34执行任务/325复制/368仓库来源精确核对。HAP31,564,598B/39F2E8A1… unsigned/uninstalled，见[v33验证](../reports/ui-source/v33/validation.md)。283 native来源/双ABI静态库精确复用v29，无新Rust构建/测试；新Task/Preferences设备NOT_RUN。本轮实际安装旧dev22并观察首页/设置，签名/ARM64运行/HUKS/full parity OPEN |

## 后续顺序

2026-09-27 跟进范围见 [dev.4 验证记录](../reports/ui-source/v4/validation.md)。原始共享快照保持固定；上游最新文件创建/删除、服务 SDK 尚未整体移植；dev.5 另行移植基础面板风格与材质跟随（[验证记录](../reports/ui-source/v5/validation.md)）。上游 Windows Core/runtime 的测试数字不是 HMOS 验收证据。

1. 从正式宿主提取平台存储会话接口；实现 HUKS 受保护密钥、稳定日志身份和单库所有者，再通过与 Windows 相同的 Store/封存/恢复契约验证。禁止用当前试验库直接替换正式库。
2. v27 开发源码已接严格原业务 source0 子草稿/祖先约束、条件父退役、固定在途 wire、原 Session 当前完整子恢复及 Index 最新 source 的 current_v2 重新编辑。后续需验新包的实际输入、保存/接续/关闭/进程重启/Unknown 设备闭环和正式 protected 权限；development marker 不代替 captured S1/S2/protected 授权，不自动重基，不将 kind1 rawfork 冲突当最终接续或将独立事务称为多对象原子。
3. 补齐Flutter多行todos映射/总量并验收dev.19新包字段计数/IME/完整粘贴、系统富剪贴板提供者、真实来源容量/严格编码、原件/正文/图片pin的保存、重启、预览、导出与移除闭环，以及图片基础手势。独立双指工具须先验provider/身份/新鲜坐标再注入，并实际复核PNG；工具构建/模型不代替设备。dev.16 MP4后续限定证据、dev.17运行与dev.18源码交付分别保留。多选/空标题、后台、真实音频输出、系统预览、完整格式、图片损坏/GIF/惯性、任意默认打开及完整Office仍待验收或补齐。继续接插件和动态UI，保持对象授权和捕获证据边界；完整资格仍OPEN。
4. 对齐设置、语言/字体、工作区布局、网络/TLS/后台生命周期。按功能记录 ArkTS、Rust、NDK 和真实设备证据，不能只看编译成功。
5. 签名后的 ARM64 真机测试、进程终止/重启/前后台/权限撤销/空间耗尽/并发开库/损坏拒绝矩阵通过后，再讨论与 Flutter 的功能等价验收。

本次 NativeNode/N-API 路线依据 SDK 实际头文件，并核对 [华为 ArkUI NativeModule](https://developer.huawei.com/consumer/cn/doc/doccenter-references/api/capi-arkui-nativemodule) 与 [Node-API](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides-V5/napi-introduction-V5)。Rust 平台支持参见 [官方平台支持表](https://doc.rust-lang.org/rustc/platform-support.html)。实际资格以本目录报告为准。

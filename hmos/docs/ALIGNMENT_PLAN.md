# 持续追平 Windows 工作台

2026-12-03 **v109 / dev99** 复用 Windows 的 TLS 身份记录、修订检查和撤销。鸿蒙以 HUKS 封装身份的加密密钥，加载保存的身份时核对原库、修订及证书摘要。[v109 验证](../reports/ui-source/v109/validation.md)

2026-12-03 **v108 / dev98** 服务启动时可单独选取已审批的出站端点。Rust 将端点和凭据的修订绑定到本次服务，在外部请求等待期间仍可停止服务或撤销相关审批。[v108 验证](../reports/ui-source/v108/validation.md)

2026-12-03 **v107 / dev97** 修正服务运行页滞留在旧状态的问题。证书配对、实际监听地址、配额用量和停止确认随 Rust 回执更新。[v107 验证](../reports/ui-source/v107/validation.md)

2026-12-03 **v106 / dev96** 已审批的服务可以从独立运行面板启动和停止。复用 Windows 鉴权、请求重放与结果查询，鸿蒙用系统文件描述符装入当次运行的 TLS 身份。[v106 验证](../reports/ui-source/v106/validation.md)

2026-12-03 **v105 / dev95** 服务管理页补齐服务配置、访问令牌和发布审批。保存时核对插件摘要、处理器及批准范围。实际服务运行与入站 TLS 继续待迁移。[v105 验证](../reports/ui-source/v105/validation.md)

2026-12-03 **v103 / dev93** 接入 OAuth 服务批准、浏览器登录、令牌刷新和本地退出。已批准的 HTTP 端点可以绑定同一插件和来源的有效账号。[v103 验证](../reports/ui-source/v103/validation.md)

2026-12-03 **v102 / dev92** 完成文件变更计划、内容和回执协议的 Rust 复用与计划持久化。实际文件变更仍需系统提供可验证的原子发布能力。[v102 验证](../reports/ui-source/v102/validation.md)

2026-12-03 **v101 / dev91** 接入目录变化观察。需要分别批准列出文件和观察目录，逐次选择系统文件夹，并在 Rust 观察线程结束后读取和确认回执。[v101 验证](../reports/ui-source/v101/validation.md)

2026-12-03 **v100 / dev90** 对照 Windows test.58 的插件库新增卡片任务弹窗。核对卡片 ID、请求参数和插件摘要后执行一次。通过操作 ID 查询提交回执。[v100 验证](../reports/ui-source/v100/validation.md)

2026-12-03 **v97 / dev87** 对照 Windows test.58 接入 API 请求头凭据管理和端点绑定。鸿蒙使用应用专属 HUKS 密钥保护凭据。HTTP 运行需同时核对端点、插件的凭据授权与凭据有效期。[v97 验证](../reports/ui-source/v97/validation.md)

2026-12-03 **v96 / dev86** HTTP 任务接入 Windows test.58 的 SSE 预览规则。提交明确接受 SSE 的 POST 后，运行中的任务显示流式正文，结果就绪后可读取完整响应。[v96 验证](../reports/ui-source/v96/validation.md)

2026-12-03 **v95 / dev85** 对照 Windows test.58 的 HTTP 任务面板接入端点选择、方法、相对路径、请求头、正文和超时。保留单次提交身份、任务控制和最近五条会话记录。[v95 验证](../reports/ui-source/v95/validation.md)

2026-12-03 **v94 / dev84** 对照 Windows test.58 接入网络与文件权限和 API 端点批准。端点绑定所选插件的包摘要、源地址、请求方法和有效期，支持查看、替换和停用。[v94 验证](../reports/ui-source/v94/validation.md)

2026-12-02 **v93 / dev83** 在卡片详情接入插件正文转换。预览步骤使用已批准的依赖，确认时通过原卡片版本和原结果提交。取消保留原文。[v93 验证](../reports/ui-source/v93/validation.md)

2026-12-02 **v92 / dev82** Windows SDK 卡片任务接入详情页。每次执行确认目标，改名沿用 Rust 的修订校验和操作记录。[v92 验证](../reports/ui-source/v92/validation.md)

2026-12-02 **v88 / dev78** 补齐 Windows「插件管理」中的外置转换工具，可先预览包与声明，再确认导入、启用、选择文本或文件并核对结果。[v88 验证](../reports/ui-source/v88/validation.md)

2026-12-02 **v87 / dev77** 对齐 Windows 主题选择、概览主题插画、主题材质与背景开关。HMOS 从「空间外观」导入主题包，导入确认后可单独启用。[v87 验证](../reports/ui-source/v87/validation.md)

2026-12-02 **v86 / dev76** 对齐 Windows 随身听的音频容器准备流程。导入前解码为可播放的音频，同名歌词继续按原文件名匹配，缺少额外密钥时显示对应提示。[v86 验证](../reports/ui-source/v86/validation.md)

2026-12-02 **v85 / dev75** 按 Flutter 圆角轮廓修正共享玻璃阴影。实际截图对照覆盖概览、搜索、五个分区摘要、卡片详情和草稿弹层，窄屏设置页可打开并返回。[v85 验证](../reports/ui-source/v85/validation.md)

2026-12-02 **v84 / dev74** 对齐 Flutter 的「待核对编辑」流程。列表区分待继续、已提交和冲突，详情可核对当前卡片与原始正文。放弃前确认，保留的较新输入可进入草稿交接恢复。[v84 验证](../reports/ui-source/v84/validation.md)

2026-12-02 **v83 / dev73** 跟进 Flutter 的草稿交接恢复弹窗。保留原始正文和待办供核对，先确认再执行对应步骤。宽屏并排查看，窄屏支持从详情逐层返回。[v83 验证](../reports/ui-source/v83/validation.md)

2026-12-02 **v82 / dev72** 对齐 Flutter 草稿历史的只读列表、详情、导出和归档。宽屏并排显示列表和详情，窄屏逐层返回。界面显示日常与归档额度，仍有未处理附件或保存请求时停用归档入口。[v82 验证](../reports/ui-source/v82/validation.md)

2026-12-02 **v81 / dev71** 对齐 Flutter 的附件放弃决定恢复弹窗及待确认、冲突、已取消和已完成状态。独立设备库验证继续原请求、取消、清理和重启读回。[v81 验证](../reports/ui-source/v81/validation.md)

2026-12-02 **v80 / dev70** 对齐 Flutter 从草稿列表进入只读回顾、核对附件及恢复编辑的路径。窄屏正文可以滚动，导出与恢复操作保留在底部。[v80 验证](../reports/ui-source/v80/validation.md)

2026-12-02 **v79 / dev69** 对齐 Flutter 的只读草稿导出。HMOS 在保留草稿列表中提供「导出草稿」，并沿用工作台弹窗的样式与返回行为。[v79 验证](../reports/ui-source/v79/validation.md)

2026-12-02 **v78 / dev68** 对齐 Flutter 手动查找歌词的曲目归属。查找窗口绑定打开它的曲目，播放列表切到下一首后仍可完成查找与选择。[v78 验证](../reports/ui-source/v78/validation.md)

2026-12-02 **v77 / dev67** 对齐 Flutter 歌词全文和查找窗口的标题区、玻璃材质、宽度与底部操作。搜索窗口关闭时立即取消查询，表单保留至淡出完成。[v77 验证](../reports/ui-source/v77/validation.md)

2026-12-02 **v76 / dev66** 本地附件预览对齐 Flutter 弹窗的 460 vp 宽度上限、标题、副标题和底部操作。空间不足时缩小媒体区域，让滚轮、双指手势和播放器直接接收输入。[v76 验证](../reports/ui-source/v76/validation.md)

2026-12-02 **v75 / dev65** 按 Flutter 图片预览补齐指针缩放和拖动惯性。原有双指缩放及附件预览入口完成窄屏和宽屏操作验证。[v75 验证](../reports/ui-source/v75/validation.md)

2026-12-02 **v74 / dev64** 随身听对齐 Windows 的同目录歌词匹配。支持目录选择的设备可一次授权一个文件夹，导入其中的音频和同名 LRC。[v74 验证](../reports/ui-source/v74/validation.md)

2026-12-02 **v73 / dev63** 实验卡编号以前台列表位置更新，卡片菜单按同一顺序定位前后卡片。宽屏验证项目单双列切换、跨列落位、空白落点和重启读回。[v73 验证](../reports/ui-source/v73/validation.md)

2026-12-02 **v72 / dev62** 工作台从卡片主体发起拖动，菜单移入卡片。项目卡采用 Flutter 的阶段入口、待办图标和详情入口。滚动区与透明页脚分开布局。[v72 验证](../reports/ui-source/v72/validation.md)

2026-12-02 **v71 / dev61** 工作台的「最近添加」读取 Rust 同一快照内的卡片首次保存顺序，修复随机编号导致的新旧卡片错排。收藏优先和标题排序遇到相同条件时，将后添加的卡片排在前面。[v71 验证](../reports/ui-source/v71/validation.md)

2026-12-02 **v70 / dev60** 对齐从收藏页新建卡片的默认收藏行为。快捷记录和普通新建复用原有草稿及 Rust 保存流程，重启恢复后沿用创建时记录的收藏选择。[v70 验证](../reports/ui-source/v70/validation.md)

2026-12-02 **v69 / dev59** 对齐分类、阶段和实验记录布局。在英文界面验证草稿重启恢复、正式保存、已保存卡片改分类及阶段变更。[v69 验证](../reports/ui-source/v69/validation.md)

2026-12-02 **v68 / dev58** 对齐 Flutter 正文的 4 至 8 行输入、160 至 350 vp 预览及 590 vp 分栏门槛。窄屏切换预览时保留当前正文及已有选区。[v68 验证](../reports/ui-source/v68/validation.md)

2026-12-02 **v67 / dev57** 将已保存待办的拖动预览和插入线复用于新卡草稿。草稿排序验证以原草稿重开及正式保存后的待办顺序为准。[v67 验证](../reports/ui-source/v67/validation.md)

2026-12-02 **v66 / dev56** 补齐已保存卡片待办的跨屏拖动。详情和编辑器各自在拖动中滚动，依据当前目标行的位置标记插入点。[v66 验证](../reports/ui-source/v66/validation.md)

2026-12-02 **v65 / dev55** 卡片详情与实时预览共用表格和正文图片布局。附件跟在正文后，文件名区域、另存按钮和草稿移除按钮各有独立触控范围。[v65 验证](../reports/ui-source/v65/validation.md)

2026-12-02 **v64 / dev54** 工作台启动从同一数据库快照分批读取卡片，普通变更和编辑保存后按原卡片身份刷新。查询逐批读取完整记录，沿用 Rust 筛选、排序和归并。[v64 验证](../reports/ui-source/v64/validation.md)

2026-12-02 **v63 / dev53** 对齐 Flutter 工作台的输入法、筛选栏和排序菜单。筛选按钮可独立换行，排序菜单限于右侧按钮的触控区域，查询状态与空结果分别显示。[v63 验证](../reports/ui-source/v63/validation.md)

2026-12-02 **v62 / dev52** 补齐工作台卡片附件摘要和收藏缩略图。导入按钮的圆角和编辑器内外触控一并校正。[v62 验证](../reports/ui-source/v62/validation.md)

2026-12-02 **v61 / dev51** 对齐工作台卡片拖动的前后插入线、预览和边缘滚动。移到新显示的卡片时读取它的当前边界，落点和保存都使用原卡片身份。[v61 验证](../reports/ui-source/v61/validation.md)

2026-12-02 **v60 / dev50** 补齐卡片详情的待办编辑和三项进度统计。复用 Rust 的 TaskId、排序以及全部完成与设置阶段同一事务。[v60 验证](../reports/ui-source/v60/validation.md)

2026-12-02 **v59 / dev49** 随身听对齐面板和曲目菜单、播放列表折叠和七种风格的进度条。曲目选择、排序和歌词继续使用现有 Rust 曲库。[v59 验证](../reports/ui-source/v59/validation.md)

2026-12-02 **v58 / dev48** 对齐随身听导入时的同名 LRC 匹配与优先级。沿用 Rust 曲库的导入和恢复事务。单选系统选择器可依次选音频和歌词。[v58 验证](../reports/ui-source/v58/validation.md)

2026-12-02 **v57 / dev47** 对齐随身听封面选择、原件保存和 48 vp 显示。Rust 曲库保存每首歌的封面引用。[v57 验证](../reports/ui-source/v57/validation.md)

2026-12-02 **v56 / dev46** 接入 Windows 随身听的在线歌词搜索界面、版本选择和自动补全开关。歌词与开关沿用 Rust 曲库事务。[v56 验证](../reports/ui-source/v56/validation.md)

2026-12-02 **v55 / dev45** 补齐本地音频的曲名、歌手和内嵌歌词导入。Rust 在原曲库事务中将标签与曲目一并保存。[v55 验证](../reports/ui-source/v55/validation.md)

2026-12-02 **v54 / dev44** 补齐共用玻璃的颜色、模糊和光边过渡。宽屏采样验证中间帧和快速切回，窄屏验证材质预览取消。[v54 验证](../reports/ui-source/v54/validation.md)

2026-12-02 **v53 / dev43** 对齐玻璃面板外部阴影的 6 vp 边界。宽屏概览、五个分区和窄屏概览、详情、设置完成前后对照。[v53 验证](../reports/ui-source/v53/validation.md)

2026-12-02 **v52 / dev42** 对齐外观设置滑块的七种形状、样式过渡和步进。全局设置拖动时预览，松手后保存，组件材质仍由应用按钮确认。[v52 验证](../reports/ui-source/v52/validation.md)

2026-12-02 **v51 / dev41** 对齐弹层的 260 毫秒开合动画。退出期间屏蔽背后的工作台点击，编辑器关闭时按顺序确认视图卸载、释放软键盘和完成草稿操作。[v51 验证](../reports/ui-source/v51/validation.md)

2026-12-02 **v50 / dev40** 对齐详情、编辑器和网络素材弹层的宽度、留白、标题区和遮罩。窄屏验证三个弹层的关闭入口，宽屏复查六个工作台分区及编辑器宽度。[v50 验证](../reports/ui-source/v50/validation.md)

2026-12-02 **v49 / dev39** 对齐 Flutter 共享画布的玻璃材质分层、默认画布的主题色和概览环形插图。440 vp 验证默认、纯色、透明三种画布，1107 vp 对照环形插图。[v49 验证](../reports/ui-source/v49/validation.md)

2026-12-02 **v48 / dev38** 对齐液体玻璃的边光方向和按下反馈，并让弹层沿用纯色画布底色。在 1107 vp 和 440 vp 模拟器分别验证边光和草稿弹层。[v48 验证](../reports/ui-source/v48/validation.md)

2026-12-02 **v47 / dev37** 对齐宽屏侧栏和外观面板的收放、导航分组及短窗口滚动。1107 vp 模拟器实测面板展开、回收空间、滚动位置和重启恢复。440 vp 继续使用独立设置页。[v47 验证](../reports/ui-source/v47/validation.md)

2026-12-02 **v46 / dev36** 对齐 Flutter 侧栏提示、底栏提示和小事清单的编辑流程。保留歌词优先级、旧完成标记和本机外观保存确认。[v46 验证](../reports/ui-source/v46/validation.md)

2026-12-02 **v45 / dev35** 对齐分区摘要的材质标识、独立编辑入口和可换行的计数区域。保留旧版共享材质与回收站入口。[v45 验证](../reports/ui-source/v45/validation.md)

2026-12-02 **v44 / dev34** 对齐设置过渡和正文输入区边线。440 vp 模拟器实测两个切换方向、页面滚动位置恢复和正文截图对照。[v44 验证](../reports/ui-source/v44/validation.md)

2026-12-02 **v43 / dev33** 快捷记录直接建卡，复用 Rust 草稿、业务请求和确认关闭流程。收藏在首次创建时生效，原请求仍可从编辑器核对。[v43 验证](../reports/ui-source/v43/validation.md)

2026-12-02 **v42 / dev32** 依据 Flutter 源码接通组件与卡片的上下文操作，以及独立材质设置的返回路径。搜索输入法打开时可用 Shift+F10 或菜单键。[v42 验证](../reports/ui-source/v42/validation.md)

2026-12-01 **v41 / dev31** 对齐 Flutter 工作台的 Ctrl+K 搜索、Ctrl+N 新建并聚焦标题，以及 Esc 退出设置。模拟器已验证 440 vp 下的搜索、空白编辑器和设置子页。[v41 验证](../reports/ui-source/v41/validation.md)

2026-12-01 **v40 / dev30** 补齐纹理 GIF 的暂停、继续和重开恢复，并接入系统动画缩减设置。[v40 验证](../reports/ui-source/v40/validation.md)

2026-12-01 **v39 / dev29** 补齐纹理画布的网络采集。使用系统图片加载和 AVPlayer，在线视频沿用背景声音与随身听交接。[v39 验证](../reports/ui-source/v39/validation.md)

2026-12-01 **v38 / dev28** 补齐纹理视频声音开关与随身听的播放交接。API26 x86_64 模拟器核对系统音量、播放器状态及居中裁切。[v38 验证](../reports/ui-source/v38/validation.md)

2026-12-01 **v37 / dev27** 接通本地背景原件的 Rust 复制及恢复，并实测 PNG、GIF 和 MP4。[v37 验证](../reports/ui-source/v37/validation.md)

2026-12-01 **v36 / dev26** 对齐玻璃边线与相反方向的外部光影。模拟器像素对照确认浅色新拟态亮侧阴影落在面板外，卡片详情和编辑器保留原输入布局。[v36 验证](../reports/ui-source/v36/validation.md)

2026-12-01 **v35 / dev25** 补齐随身听播放按钮与播放器的状态同步。API26 x86_64 模拟器验证本地 WAV 播放、暂停时跳转、后台暂停和本地 LRC 导入。[v35 验证](../reports/ui-source/v35/validation.md)

2026-12-01 **v34 / dev24** 已完成字体设置的系统文件选择、完整原件校验和应用。模拟器实测 TTF、OTF、坏文件、取消、默认字体和 TTF 重启恢复。下一批重点为真实音乐操作和未覆盖的页面画面。[v34 验证](../reports/ui-source/v34/validation.md)

2026-10-09 **v33 历史检查点**：待确认任务在详情和现有卡编辑器均提供“确认已完成 / 确认未完成”，不再由普通勾选框推断方向。决定绑定原卡快照、实际 TaskId、CAS 与页面归属，未知结果保留原请求，迟到或不完整回执不能清除它。外观设置已接入独立 `AppearancePreferences`：读取失败禁写，保留未知 JSON 值的原 literal；保存必须通过原字节核对、put、flush 和准确读回。同 namespace 的跨页面在途调用保持屏障，未知结果须显式核对，再单独保存预览。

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

2026-10-07 **v23 历史检查点**：完整状态快照门禁避免混合 props 打断 Todo formatter，恢复选区回调按焦点及实际 controller 标记分类。755 模型、最终 API26 构建与 337 输入核对通过，最终 `935E1B2E…` 包设备 NOT_RUN；首个 `3116FBB8…` 候选恢复仍 FAILED_OR_UNKNOWN，保留关闭未执行。新原 wire 持久恢复/source0 交接仅为候选设计，未进入生产。完整追平目标保持 OPEN，见 [v23 验证](../reports/ui-source/v23/validation.md)；下文 v22 与更早记录保留历史事实。

目标：持续跟进 `01a085bd-7a94-7f93-8a1f-1ecf417f5ee3`，直至 HMOS 追平 Windows 侧 UI 与大部分实现。独立 `hmos/` 工程、Rust 复用、ArkUI/NDK 路线不变；只推送 `codex/ArkTsUI`，不合并主线。

2026-10-07 v22 历史增量为 [恢复门禁修复与严格业务基础检查点](../reports/ui-source/v22/validation.md)：恢复标志和 lease 挂载归属改为响应式状态，解除恢复后 Add 禁用；新 `editor_save` / `editor_commit_inspect`、单事务 `continued_todos` 和独立 ETS 协调器已实现。准确原请求/publication/历史 result、Unknown 同 wire、恒定 root/latest baseline 与全文未知字段保留已有专项/Store/ETS证明。**新基础未接 Index，业务 source0 子草稿交接、产品在途原 wire 跨进程恢复和完整目标仍 OPEN**。原 rawfork 不自动解除 source 冲突；[v21报告](../reports/ui-source/v21/validation.md)及更早证据不追改。

设备已安装独立 UI 候选 **96C0AB68… /28,799,011字节**（f9加两项状态修复、旧b486 native，新业务源未包含）。公开D恢复与Add空行限定PASS；首次文字输入仍FAILED_OR_UNKNOWN，之后独立恢复PASS准确读回`first 汉字 🧪 é.`。随后保留关闭仍FAILED_OR_UNKNOWN，因未完整捕获事件而停止清理，现编辑器打开且草稿保留，不声称关闭/业务保存闭环完成。最终fresh新native产品742模型/HAP9.653s/29,101,587字节/41688FDA…通过但未安装，候选设备结果不能替代；旧失败证据保留。

2026-10-07 此前交付的 [主页面 UI 集成源码检查点](../reports/ui-source/v20/integration/validation.md)：新卡多行待办与输入协调已接入 Index，粘贴/自动标题完整选区交接及迟到输入守卫已补。交付时版本号仍 dev19，新 UI 未设备验收；旧草稿清理成功后迟到输入的新身份持久接续尚未实现，完整目标 **OPEN**。此前 [dev20 源码检查点](../reports/ui-source/v20/checkpoint-status.md) 尚未接入 Index 的记录及其617项模型、123项Rust和实际Flutter/Dart对照保留为历史限定证据，以下记录同样保留各轮交付时事实。

2026-10-07 dev.19：字段按真实 Flutter `characters 1.4.1 / Unicode 16.0.0` 的 grapheme 规则计数，标题/传入待办字段/假设/结论/正文上限分别为 **60/1000/5000/10000/20000**。当前UI的待办字段仅为待添加单条输入，未复现Flutter全部已有行与待添加行的聚合1000和行间选区模型。粘贴先异步检查选区替换后的完整未来文字，再导入原件；确认 pin 后用实际资产引用重检，失败保留已确认附件。移除编辑控件的 UTF-16 `maxLength`，显示异步计数，超限完整输入保留；raw journal/IME 沿用既有结构与字节预算，业务保存和粘贴拒绝活跃 composing 或超限。待办重命名成功回执仅在原 owner、epoch 和完整输入一致且无 composition 时关闭编辑器，迟到候选继续保留。真实 Flutter 的 **1,198 组完整对照 PASS**，完整实际 ETS 模型 **535/535 PASS**，Rust **106 PASS**，三项默认条件 ignored 已单独 fresh 比较通过。最终 **0.1.0-hmos-dev.19 /1000019** 的 API26 未签名 debug HAP **SUCCESS /11.302s**，**28,164,478 字节**，SHA-256 `F7A913980CF3213536820727A677EEC04EA169FE2B65CE16E305F352D14BE4EC`；见 [dev.19 验证记录](../reports/ui-source/v19/validation.md)。**dev.19/dev.18 均未安装，当前设备仍 dev.17，新包设备验收 NOT_RUN**。完整 Windows/Flutter 对齐目标仍 **OPEN**。

dev.19 已改正旧 dev.18 字段按 UTF-16 计数的误限，并将待添加单条待办输入从500提高到1000；Flutter多行待办聚合和行间选区模型仍未齐。富转换输出也按 Unicode16 grapheme 检查。完整 worker/转换输出/序列化及共享业务字节预算仍独立生效，不保证 20,000 grapheme 一定可保存。直接输入保留超限，与实际 Flutter 默认 formatter 的自动截短行为存在明确差异；系统 IME、选区 affinity 和全篇连续选择仍未齐。独立 API26 双指测试工具已构建 main/test HAP，10 项工具模型通过，但未安装、未注入实际设备手势；不能计作图片手势验收，见 [字段审计](../reports/ui-source/v19/editor-field-policy-source-audit.md)与 [双指测试工具审计](../reports/ui-source/v19/image-multipointer-tester-audit.md)。

2026-10-07 dev.18 历史交付：剪贴板来源按真实 Flutter UTF-16 单元限制分档，修复中文/emoji 被旧 2 MiB 字节上限误拒，以及系统 Unicode RTF string 无编码标记导致的 ANSI 误读；图片基础手势修复焦点、边界、识别器接管和旧事件身份。最终 **0.1.0-hmos-dev.18 / 1000018**，完整实际 ETS 模型 **464/464 PASS**，Rust 主机 **98 PASS**，两项条件实际 Flutter 对照单独通过，ARM64/x64 原生重新构建。API 26 未签名 debug HAP **SUCCESS / 6.782 s**，**27,866,016 字节**，SHA-256 `910F3069B7979E5F8C6CF9E7DC770DF6E342725D493798DDE38F317524DB7DE2`。本轮为源码、模型与构建分支交付；**dev.18 未安装，设备验收 NOT_RUN**，设备仍为 dev.17。见 [dev.18 验证记录](../reports/ui-source/v18/validation.md)。完整 Windows/Flutter 对齐目标仍 **OPEN**。

dev.18 来源上限为 plain/HTML/XML **2 Mi UTF-16 单元**、RTF **8 Mi**，分别使用 **6,291,459 / 25,165,827 bytes** 包络；RTF 8 Mi 只对齐 Flutter 可达的 **无插件本地分支**，正式 RustStudioPlugin 仍统一 2 Mi 单元且插件请求 64 KiB，无异常 fallback。系统 Unicode RTF string 保存为确定性 **UTF-8+BOM serialization**，不声称原始 document bytes；ArrayBuffer 原件逐字节保留。孤立 surrogate 在编码前拒绝，合法 emoji/有意 U+FFFD 在读取层保留；native RTF 输出仍保守拒绝 U+FFFD，严格损坏编码/NUL/不支持 RTF 与 Flutter 宽松解码有差异。64 MiB/20 槽/sidecar 与草稿 pin 预算未放宽，该轮字段 grapheme 误限和待添加单条500限制已由dev.19改进；Flutter多行待办总量模型仍未齐；Flutter 200 MiB 附件容量仍未对齐。

2026-10-07 dev.17 历史交付：接入授权 PasteButton 的系统剪贴板快照，按实际提供的 plain/HTML/RTF/Spreadsheet XML、原始二进制图片/文件和 PixelMap 准备原件，复用 durable import/pin；HTML 内嵌图片仅在确认 pin 后替换为持久资产引用。一次性来源绑定剪贴板 changeCount 和编辑目标，URI 不进入文件选择器授权表、不持久保存或跨读取复用；先完整检查正文、槽位和预算，再逐项确认，未知导入保留原请求。原件、转换、图片提取和冻结选区插入已有源码与模型覆盖；**真实系统富内容粘贴、Office 提供者及保存/重启/导出闭环 NOT_RUN**。最终版本 **0.1.0-hmos-dev.17 / 1000017**，完整实际 ETS 模型 **402/402 PASS**，API 26 未签名 debug HAP 构建 **PASS / 9.467 s**；包 **27,815,034 字节**，SHA-256 `D9DECC46BB0E953BB56A4CDC5DBBB71D0B863E6380C273CC677B73C36689C03F`。301 项构建输入 disk 核对 PASS，staged 核对以最终日志为准，见 [dev.17 验证记录](../reports/ui-source/v17/validation.md)。本轮按用户要求只交付分支源码和构建，不新增设备流程。

dev.17 交付时的容量差距（来源字节限制已由 dev.18 改进）：原生转换上限为 2 MiB 原件字节，Flutter 来源上限按 2 Mi UTF-16 单元计；较大富格式原件可在附件预算内保留，但转换失败须明确提示。系统快照最多 20 条记录，展开图片/原件仍共用剩余 20 个 spool 槽和含 sidecar 的 64 MiB 预算，不能据此宣称 Flutter 200 MiB 附件容量等价。该轮字段UTF-16计数和待添加单条500限制已由dev.19改进，Flutter多行待办聚合/行间选区仍未齐；直接输入控件、IME、全篇连续选择、生产捕获证据链及 HUKS 保护仍未补齐。

这是目标的验收清单，不把单轮构建或小功能交付当成最终完成。dev.16 历史交付 **dev.16 / 1000016** 修复实际 dev.15 中心单击无法显示媒体控件的问题：隐藏控件阻止整个子树命中，手势和控件节点按预览令牌重建。实际 ETS 模型 **303/303**、API 26 HAP 构建通过，最终未签名 HAP 为 **24,857,891 字节 / A97122…**。已在既有 x64 模拟器安装、读回版本并恢复同一 `HMOS-media-20261007-A` 草稿的 WAV/MP4 两个 pin；原生 WAV 两次为 **0:00 / 0:12、无自动播放**，中心单击后实际显示控件，播放0:01推进至0:03及暂停后两次0:06通过。首次全屏进入横屏但驱动裁剪断言停止，阶段 **FAILED_OR_UNKNOWN**，只读横屏状态核对通过；首次Back驱动在动作前停止，修正驱动后fresh Back恢复1320×2232竖屏/正常系统栏及同0:06预览、关闭回同编辑器两份原附件ID/名称通过，PNG已复核。按用户现在推送要求，本轮收束为媒体点击修复交付，不开展新的多选设备流程；seek/全屏手势、视频/系统文件预览没有本轮完成结论。见 [dev.16 验证记录](../reports/ui-source/v16/validation.md)。本轮四个双架构 so 与 dev.15 完整解压字节一致、native 源码无差异，298项构建输入从工作文件和暂存索引均核对PASS且匹配最终A971包，见[工作文件核对](../reports/ui-source/v16/build-manifest-disk.log)与[暂存核对](../reports/ui-source/v16/build-manifest-staged.log)；没有新 Rust 测试、ARM64 构建、真机或签名资格。完整对齐目标仍 **OPEN**。

dev.16 后续媒体观察单独记录：同一已安装 `A97122…` 包的 MP4 0:00/0:12 准备且无自动播放、播放时间推进、暂停稳定、横屏全屏、左右双击 ±10 秒/水平拖动、普通进度拖动和 Back 返回竖屏已有真实限定 PASS。初次 Back 驱动错误仍保留；Home 尝试后仍在应用内，后台生命周期为 **NOT_QUALIFIED**。这些结果不证明 dev.17 设备运行，也不证明真实音频输出、完整格式矩阵或系统文件预览，见 [后续限定验证](../reports/ui-source/v16/follow-up-validation.md)。

dev.15 历史源码交付：补齐单批最多 20 个且受剩余额度约束的多选，顺序处理全部 URI、独立导入身份和确认后空标题填充；迟到结果不覆盖新标题，失败/Unknown/停止或编辑器变化保留已确认项及原请求。清理等待后复查原 owner，pin 与标题同次保存，切换编辑器清空旧进度；媒体补控件显隐/计时/过渡、全屏水平 seek 与双击 ±10 秒。303 项模型/HAP 构建通过，包为 24,856,916 字节 / `7347C8…`，交付时设备 NOT_RUN，见 [原验证报告](../reports/ui-source/v15/validation.md)。后续在实际 dev.15 包上复现单击后控件仍不可见、关闭可响应，负面截图另存 [device-current](../reports/ui-source/v15/device-current)，不追改原报告。旧 dev.14 / `43E402…` 包上的 WAV 准备/播放暂停/seek/全屏返回/关闭基线不能替代 dev.16 尚未确认的阶段。dev.15 原生四库字节与 dev.14 相同、228 冻结哈希匹配、122 上游路径未同步，均为该轮范围的证据。

dev.14 历史交付：接入无自动播放、播放/暂停、进度/时长、后台暂停、原生全屏及恢复，以及普通文件系统预览与显式结束查看清理。该轮 226 项模型/HAP 构建通过，最终包安装与公开文字草稿恢复已验，但其选择观察停在未找到精确 WAV、零附件，未取得媒体或系统预览运行结果；当轮事实保留于 [dev.14 验证记录](../reports/ui-source/v14/validation.md)。后来新增的旧包 WAV 基线证据另记 dev.15，不追改历史报告，也不用于证明新包未验功能。普通文件系统预览仍不等于任意格式默认应用打开。

dev.13 历史交付：在 dev.12 URI 附件导入、原 durable staging、草稿 pin 和按修订导出基础上，接入 Markdown 内嵌图片、图片读取/解码状态、缩放/受限平移/复位及编辑器附件行导出。该轮 Rust 主机 72 项、实际 ArkTS 模型 163 项与 API 26 HAP 构建通过；最终包 x64 模拟器已验中文名称引用的图片、按钮 125% 放大/100% 复位和未发布 pin 的导出字节一致。测试卡保存后的表格图片、缺失/远程提示与重启无新增草稿通过；查询观察中断后核对现有卡，未重复保存。移除图片后保存前即更新为缺失提示；显式保存/重启保持同一卡身份、原始 Markdown 不变、零附件且无剩余 raw journal。原生双架构库复用 dev.12 字节，真实手势/损坏解码/GIF 未验收，完整范围见 [dev.13 验证记录](../reports/ui-source/v13/validation.md)。

保留 dev.11 阅读详情/卡片菜单/五页持久顺序、dev.10 Markdown/授权粘贴、dev.9 raw journal 和 dev.4–8 的待办、材质、边框修复、响应布局、懒加载瀑布流与 Rust 查询。dev.12 的 Windows 主机范围见 [附件主机验证](../reports/ui-source/v12/attachment-host-review.md)，该版 x64 原生附件/FD 与实际 UI 闭环另记 [dev.12 验证记录](../reports/ui-source/v12/validation.md)，旧包证据不能充作本轮回归。真机、生产保护和完整功能对齐仍开放。

2026-10-05 dev.12 只读版本跟进：原参照工作树 `build/io-safety-refactor` 为 `925fb8ca6563dcb7de38db8fbdf6b005f9ad5420` / `0.1.9-test.57+61`；较新 Windows 汇合工作树 `build/win-cloud-20261005` 为 `772466177fe589cee53bc633e69f411c34610104` / `0.1.9-test.58+62`，另有 `build/windows-sdk-reconstruction` 的 `20669f671152972470340a65eac3458dd2f61b4d` / 同应用版本。三者所查主界面、附件、富文本、草稿和暂存源码 Git blobs 相同，相关工作文件 clean；文件换行差异不代表源码功能变化。功能源线程当前仍在构建 Windows 测试组和示例插件宿主流程。具体排序语义和平台边界见 [dev.11 上游审计](../reports/ui-source/v11/upstream-audit.md)及 [原生交互审计](../reports/ui-source/v11/platform-audit.md)；源任务编译进展不等于 HMOS 或普通工作台已具备相同资格。

2026-10-07 dev.13 再次只读检查：Windows 汇合 HEAD 为 `e83cdf1d3506b001d07ffceaaa9f98b688bcc150`，另外两个参考 HEAD 与上述历史观察相同。三个工作树所查 17 个 UI/附件/Markdown/草稿/暂存源码 Git blobs 仍一致，相关工作文件没有未提交修改；不扩大为整个 SDK 或工作树资格。功能线程当时仍在修复 Windows pipe/ConPTY 错误传播，最终结果未取得。观察时间、源码位置与边界见 [dev.13 上游审计](../reports/ui-source/v13/upstream-audit.md)和 [平台审计](../reports/ui-source/v13/platform-audit.md)。

dev.14 三个参照 HEAD 与 dev.13 相同；四个主界面/附件 Dart blobs 一致且相应工作路径 clean，并核对实际安装的 `media_kit_video 2.0.1` 控制实现。本应用显式使用 MaterialVideoControls，单项媒体的上一项/下一项被隐藏。dev.15 再次检查实际依赖后明确：全屏水平 seek 与双击 ±10 秒为当前参照的启用设计；纵向音量/亮度依赖 `onVolumeChanged` / `onBrightnessChanged`，`attachment_view` 没有传入，因而当前参照默认禁用，不能称为已默认启用的手势目标。dev.14 的源线程快照记录 12 项 Windows 输出/等待修复测试通过；dev.15 最新快照仍在处理进程输出结算与会话接口，未提供新完整 SDK/VM 资格，不计入 HMOS 验收。见 [dev.15 上游审计](../reports/ui-source/v15/upstream-audit.md)与 [媒体控制源码审计](../reports/ui-source/v15/media-controls-source-audit.md)，dev.14 原报告保留当轮观察。

附件 UI 可直接对照 Windows 工作树 `lib/main.dart:5439` 的导入/空标题补齐、`:5498` 的正文/预览、`:5596` 的富剪贴板插入和 `:5857` 的附件行；`lib/attachments/attachment_view.dart:41` 提供类型图标、扩展名、大小、点击预览/默认打开、导出和移除，`:141` 提供音视频播放与图片缩放；`lib/content/idea_markdown.dart:61` 按名称/位置/资产 ID 解析 `attachment:` 图片。`lib/attachments/clipboard_import.dart`、`office_clipboard.dart`、`file_access_native.dart` 是后续平台设计来源。`main.dart` 未直接实例化 `EditorDraftBinding` / `EditorDraftSession` / `EditorDraftWorkspace`，其原专项测试资格不能继承到 HMOS raw journal。

dev.15 的 [后续对齐审计](../reports/ui-source/v15/next-parity-audit.md) 保留当时 **NEXT_PROPOSAL_ONLY** 的事实；dev.17 已实现本地授权快照、原件和正文转换、内嵌资源提取、确认 pin 后引用映射及冻结选区插入。真实系统提供者、完整 Office 和保存/重启/预览/导出/移除设备闭环仍 **NOT_RUN**；具体格式须按实际提供者分别验收，见 [dev.17 验证记录](../reports/ui-source/v17/validation.md)。

dev.8 已接入原 `query_plan_v2` 的分页过滤、稳定排序和归并，复用已冻结且与上述参照逐字节相同的 `query_v2` / codec / TaskId / 卡片业务块，替换正常视图的 ArkTS 内存筛选。查询调度新增来源单独记录；不全量覆盖 `shared/reference.json`。该轮 Rust 12 项、纯 ArkTS 模型 10 项、OHOS x64 原生 13 项检查通过；该版最终包 440 vp 的查询 UI、重启读取与单列四卡遍历通过。证据及未闭合资格见 [dev.8 验证记录](../reports/ui-source/v8/validation.md)。

| 范围 | 当前状态 | 达标证据 / 后续工作 |
|---|---|---|
| 首页、导航、分类卡片、收藏、编辑器、响应布局 | dev.8 新包已验 440 vp 单列、744 vp 两列的查询、四卡间距/遍历/重排；dev.7 保留 16 张交错高度设备回归，dev.6 保留 880/1488 vp 面板与位置恢复。完整响应矩阵仍未追平 | 真实 Flutter 源码与 HMOS 在手机/平板宽度、浅/深主题逐页对照；列表、弹窗、键盘、返回流程实际可用；大库内存/帧时与隐藏节点资源资格不能用可访问性节点数替代 |
| 工作台快捷键、菜单与焦点 | v42 补齐组件与卡片菜单及材质返回。API26 x86_64 模拟器验证搜索框的快捷键和卡片的右键、长按。v41 验证 Ctrl+K、Ctrl+N、Esc。[v42 验证](../reports/ui-source/v42/validation.md) | 实测物理键鼠、宽屏侧栏和工作台任务的键鼠路径。 |
| 工作台卡片排序 | v73 宽屏项目页实测跨列移动、列间取消、恢复单列以及重启读回。v72 从卡片主体发起拖动。v61 确立按当前卡片边界判断前后落位与边缘自动滚动。[v73 验证](../reports/ui-source/v73/validation.md) · [v72 验证](../reports/ui-source/v72/validation.md) · [v61 验证](../reports/ui-source/v61/validation.md) | 新版整卡拖动的跨屏边缘滚动、物理键鼠和折叠状态切换待设备验收。 |
| 卡片附件摘要和收藏缩略图 | v62 对齐附件数量、首个文件名和 56 vp 收藏缩略图。沿用 Rust 的附件读取和校验。[v62 验证](../reports/ui-source/v62/validation.md) | 宽屏、其他图片格式和密集收藏视口的解码表现待设备验收。 |
| 宽屏侧栏、外观面板和标题栏 | v47 使用 Flutter 的宽度及动画曲线。1107 vp 验证外观栏滚动保留及双侧关闭后重启恢复，440 vp 验证独立设置入口。[v47 验证](../reports/ui-source/v47/validation.md) | 双折切换、其他宽度、物理输入和 ARM64 真机仍待验证。 |
| 侧栏提示、底栏提示和小事清单 | v46 提示按 14 秒轮换，设置页支持改文案、增删、排序和恢复默认。小事清单按条目 ID 保留完成状态。[v46 验证](../reports/ui-source/v46/validation.md) | 验证宽屏侧栏和物理键鼠拖动、设备减少动效开关及播放歌词切换。 |
| 快捷记录 | v43 发送、回车及菜单共用直接保存，复用原事务。项目、实验、收藏在 API26 x86_64 模拟器核对。[v43 验证](../reports/ui-source/v43/validation.md) | 补实际输入法候选、设备异常回复及 ARM64 验证。 |
| 七种风格、玻璃模式、深度、色盘、组件材质跟随 | v49 补齐共享液体玻璃画布的底层材质并对齐默认画布和概览插图的颜色。v48 液体玻璃边光跟随指针，纯色画布的弹层取画布底色。v45 各分区摘要独立使用材质。v44 去除正文编辑区的重复内框与滚动条。v36 对齐三个样式的亮侧外部阴影。[v49 验证](../reports/ui-source/v49/validation.md) · [v48 验证](../reports/ui-source/v48/validation.md) · [v45 验证](../reports/ui-source/v45/validation.md) · [v44 验证](../reports/ui-source/v44/validation.md) · [v36 验证](../reports/ui-source/v36/validation.md) | 逐页对照不同风格、主题和宽度下的边线及材质跟随。Flutter 的背景折射仍待对齐。 |
| 玻璃面板绘制边界 | v53 主阴影和亮侧阴影共用 6 vp 裁剪。两台模拟器完成同位置截图，并对概览、分区摘要和详情采样。[v53 验证](../reports/ui-source/v53/validation.md) | 继续核对深色、其他样式及各弹层的像素表现。 |
| 玻璃材质过渡 | v54 磨砂、超透和液体玻璃间使用 360 毫秒曲线，颜色、模糊和光边从当前帧继续。宽屏截取中间帧，窄屏确认局部预览可取消。[v54 验证](../reports/ui-source/v54/validation.md) | 深色、其他样式、帧率和支持原生沉浸材质的设备待验。 |
| 设置过渡与位置 | v44 对齐工作台与设置的 320 毫秒画布过渡。440 vp 双向截图、工作台卡片位置和设置首页滚动位置恢复通过。[v44 验证](../reports/ui-source/v44/validation.md) | 实测其他宽度、系统减少动效和设置子页的过渡。 |
| 外观及材质滑块 | v52 对齐七种轨道和滑块形状、180 毫秒形状过渡及设置步进。触控使用原生 Slider，全局设置松手后写入偏好。[v52 验证](../reports/ui-source/v52/validation.md) | 复查深色主题的逐控件像素、系统减少动效、物理键鼠和辅助功能读屏。 |
| 详情、编辑器和网络素材弹层 | v51 对齐三种弹层的淡入淡出与缩放。v50 统一标题区、玻璃边缘和背景遮罩。[v51 验证](../reports/ui-source/v51/validation.md) · [v50 验证](../reports/ui-source/v50/validation.md) | 复查真机软键盘、高对比主题与系统减少动效开关。 |
| 字体、语言、背景、窗口行为 | v40 接通本地与网络 GIF 暂停和继续。v39 接通网络素材，v38 接通背景视频与随身听交接，v34 实测字体导入和恢复。[v40 验证](../reports/ui-source/v40/validation.md) | 验证 HTTPS 实机、全页面字体、宽屏与可访问性，补其他编解码器和完整动态文案。 |
| 外观偏好读取、完整保存与未知结果 | v33实际Index接独立AppearancePreferences，同原namespace/key；坏/未读原值禁写、未知JSON值literal保留，preflight/put/flush/accurate readback，同namespace跨页live屏障；明确状态、显式恢复和另行保存预览。61模型/32Index及独立6交接向量限定PASS，最终全量已含 | 真实ArkData顺序/持久性、设备重启/断电NOT_RUN；进程内屏障不等于跨进程CAS或崩溃journal；不能用构建成功称数据保护已全面验收 |
| 卡片、TaskId、分类/阶段、回收站 | v60 卡片详情接入新增、改名、排序、移除、阶段设置及批量完成。沿用 v33 的明确待确认动作、TaskId 和原修订核对。固定请求的回执异常时保留输入并等待原操作核对。[v60 验证](../reports/ui-source/v60/validation.md) · [v33 验证](../reports/ui-source/v33/validation.md) | 旧版歧义任务的设备决策、任务迁移、边缘自动滚动及物理键鼠矩阵仍待验证，保留未知字段和删除时间规则。 |
| 字段字数、待办输入、完整未来粘贴 | Unicode16/formatter原对照保持，Index新卡多行1000/100行及create TaskId已接；v24 AFF普通字段恢复焦点门禁、83B一次性Todo初建能力已冻，B62旧native候选准确恢复公开D/13/1000与keep关闭限定PASS | 补新文字/IME/多行编辑和业务保存重启的设备闭环；SDK未交付事件/实时formatter/任意候选恢复/连续选择仍OPEN，恢复和保留关闭不代替保存验收 |
| 查询、排序、大库加载 | v64 工作台分批传输同一快照，按卡片刷新变更。读取和手动排序上限为 10,000，写入继续受事件预算约束。v71 在工作台查询中按首次保存顺序处理最近添加和同排序键的卡片。[v64 验证](../reports/ui-source/v64/validation.md) · [v71 验证](../reports/ui-source/v71/validation.md) | 界面在完整快照核对后发布工作台。新版上限下的峰值内存、首屏时延、滚动帧时和正式宿主待验。 |
| 正式 Rust 宿主和存储会话 | v126 鸿蒙私有库已接入 HUKS 签名密钥保护、单库写入租约与审计封存。[v126 验证](../reports/ui-source/v126/validation.md) | 继续接入库选择、保护文件备份与资料库恢复，核对原库身份和系统密钥作用域 |
| 持久草稿、S1/S2、未知结果核对 | v25 原请求保存、S1 close、S2/S3 source0 business handoff 保留；v27 Index 已接实际父历史/当前完整子 writer 重启恢复，读取不提交业务或生成新操作，原 Session 已知结果及各项 Unknown/wire 保留 | 新 native 保存/关闭/重启设备闭环、protected 捕获、SDK 未交付事件及跨进程全局配额资格仍 OPEN；显式核对固定退役/close，不能复活 inactive parent |
| 严格业务、当前 V2 正文与 own 接续 | v27 ordinary CardView 已据真实 decode/Origin 分类，详情重新编辑读最新完整 source/revision 并接 current_v2，保 TaskId/元数据 bytes；active原Session仍按continued_todos接续。191库+3附件和实际两类来源/迁移/新修订Store检查通过 | 不投影 old own LF，不自动重基，不把独立 plan/child/retire/close 事务称为多对象原子；本轮事务实现未改、未重跑旧fault vectors；完整设备/任务编辑/产品资格 OPEN |
| 附件、剪贴板、Markdown/富文本、导入导出 | dev.19在dev.17/18快照/原件/富转换基础上将完整输出改为Unicode16 grapheme≤20000，回执绑定完整UTF-16/UTF-8长度和版本；完整未来选区粘贴异步preflight及pin后重检。原source限制、SHA、64MiB/20槽/sidecar保持。独立API26双指tester编译main/test HAP与10工具模型通过，未安装/执行设备手势 | 本轮Rust106和三项条件Flutter对照fresh通过；完整ETS/HAP/native身份见v19最终验证。系统富内容/Office持久闭环、dev19字段/IME与图片手势设备NOT_RUN。RTF插件仍2Mi+64KiB，无异常fallback；严格坏编码/RTF U+FFFD、直接输入formatter行为、更严格字节预算、200MiB容量、完整格式/惯性/GIF仍有差距 |
| 音乐、歌词、解密 | v59 补齐随身听菜单、曲单展开过渡和进度条样式。模拟器验证 MP3 点按播放、切至 FLAC、暂停后跳转和页脚定时歌词。v58 支持导入时匹配用户选取的同名 LRC。v57 保存歌曲封面。v56 支持 LRCLIB 搜索及自动补全。dev25 验证 WAV 播放和后台暂停。[v59 验证](../reports/ui-source/v59/validation.md) · [v58 验证](../reports/ui-source/v58/validation.md) · [v57 验证](../reports/ui-source/v57/validation.md) · [v56 验证](../reports/ui-source/v56/validation.md) · [v35 验证](../reports/ui-source/v35/validation.md) | 补真实键鼠、其他音频格式和中断场景。按目录授权查找同名 LRC 和格式解密待实现。 |
| 插件包、动态 UI、HTTP/服务/文件任务 | v106 接入服务运行、HTTPS 监听与原请求结果查询。v105 接入服务配置、访问令牌与发布审批。v103 接入 OAuth 账号授权、持久化、刷新和 HTTP 端点绑定。v102 复用文件变更计划、内容和回执编码。v101 接入目录变化观察与独立批准。v100 接入插件内容的创建、编辑、读取与回执查询。v99 接入系统选中文件夹的直属条目分页读取。v98 接入系统选中文件的读取与校验。v97 接入受保护的 API 请求头凭据和端点绑定。v96 接入 SSE 实时预览。v95 接入单次 HTTP 转发任务。v94 接入网络与文件权限和 API 端点批准。v93 接入正文预览与提交。v92 接入按单张卡片或附件授权的 SDK 任务。[v106 验证](../reports/ui-source/v106/validation.md) · [v102 验证](../reports/ui-source/v102/validation.md) | 服务出站资源、受保护的服务端身份、OAuth 公网服务实测、共享目录原子发布和文件变更执行待完成。 |
| 分发与资格 | v64/dev54/1000054，双 ABI API26 调试包，214 项 Rust 检查及 1,417 项界面与工具回归通过。x86_64 模拟器验证独立库从 320 张保存到 321 张并重启读回。分支 `codex/ArkTsUI`。[v64 验证](../reports/ui-source/v64/validation.md) | 正式签名、ARM64 运行、各分区和样式的界面与交互仍待验证。 |

每一轮更新源码观察与实际功能证据，保护 `shared/reference.json` 的冻结来源。上游在途代码不得未经审查直接覆盖。新版本截图、测试日志和构建输入哈希分别记录，旧图不能被当成新包验收。

远端推送失败时保留本地提交；必须读取远端分支确认是否收到，再决定是否重试。其他任务对 `main` 的更新不属于本任务操作，不重置、不覆盖。

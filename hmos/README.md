# Morrow HMOS

2026-12-11 **v210 / dev200** PDF 阅读器可查找文档文字并跳转到命中页。本页文字可选中，或复制到系统剪贴板。阅读器保留原版页面预览。[v210 验证](reports/ui-source/v210/validation.md)

2026-12-11 **v209 / dev199** PDF 附件可在应用内逐页查看、跳页和缩放。页面来自经过校验的原件，附件行保留原件导出，阅读器提供系统默认应用入口。[v209 验证](reports/ui-source/v209/validation.md)

2026-12-11 **v208 / dev198** 对照 Flutter 的标题必填提示，保存空标题时在输入框下显示错误并将焦点移回标题。输入有效标题后可继续保存同一份草稿。[v208 验证](reports/ui-source/v208/validation.md)

2026-12-11 **v207 / dev197** 已保存卡片的编辑器和详情共用 54 vp 待办输入框，聚焦时显示浮动标签与主题边线。保留选区粘贴、回车和点按新增。[v207 验证](reports/ui-source/v207/validation.md)

2026-12-11 **v206 / dev196** 已保存待办可在详情和编辑器中用 Tab 按任务顺序导航。跨行走到下一条的可用操作，Shift+Tab 可返回上一条。新增和阶段按钮随输入及选中阶段进入焦点顺序。[v206 验证](reports/ui-source/v206/validation.md)

2026-12-11 **v205 / dev195** 待办移除和批量完成使用 Flutter 的确认说明与操作文案。键盘可切换和确认操作，取消后回到发起按钮。双模拟器验证同名待办按 TaskId 独立移除。[v205 验证](reports/ui-source/v205/validation.md)

2026-12-11 **v204 / dev194** 卡片详情的待办输入使用 Flutter 样式的浮动标签与主题边线。切换分类或重开详情后，阶段回到已保存值。空待办显示三项计数，也能确认并保存阶段。[v204 验证](reports/ui-source/v204/validation.md)

2026-12-10 **v203 / dev193** 正文聚焦时使用 Flutter 主题的细圆角边线，正文和字数计数按主题内距对齐。宽屏分栏和窄屏预览均已复测。[v203 验证](reports/ui-source/v203/validation.md)

2026-12-10 **v202 / dev192** 用 `Ctrl+Shift+Home/End` 选择到文档首尾后，按 Shift 加方向键可从活动端继续选择，保留原锚点。横向选择保留完整字素，按词选择跳过标点和空格。[v202 验证](reports/ui-source/v202/validation.md)

2026-12-10 **v201 / dev191** 保留的草稿可从审阅页直接退役。退役释放活动草稿名额，原文仍可在草稿历史中查看。结果待核对时，可从草稿列表核对原操作。[v201 验证](reports/ui-source/v201/validation.md)

2026-12-10 **v200 / dev190** 编辑器底部状态区按内容收缩，长回执可单独滚动。系统键盘弹起时依然能看到正文、保留草稿和保存按钮。[v200 验证](reports/ui-source/v200/validation.md)

2026-12-10 **v199 / dev189** 实验卡片详情采用 Flutter 的字段标题、空值文案和分组间距。点按或按 Tab 可聚焦「假设」与「观察与结论」，复制后可将原样文字和换行粘回编辑器。[v199 验证](reports/ui-source/v199/validation.md)

2026-12-10 **v198 / dev188** 卡片编辑器的粘贴和导入按钮按可用宽度换行，当前粘贴目标居中显示。Markdown 预览正文对齐预览区左沿。[v198 验证](reports/ui-source/v198/validation.md)

2026-12-10 **v197 / dev187** 列表标题和筛选组按 Flutter 的工作台布局排列，筛选组在空间充足时靠右，在窄屏长译文下整组换行。选中的筛选按钮使用当前样式的凹陷绘制。[v197 验证](reports/ui-source/v197/validation.md)

2026-12-10 **v196 / dev186** 选区刚改变时可以继续粘贴。正在保存的草稿先完成写入，接着核对原选区和剪贴板，再写入正文和附件。[v196 验证](reports/ui-source/v196/validation.md)

2026-12-10 **v195 / dev185** 卡片编辑器复制和剪切时写入本机纯文本剪贴板。粘贴回正文只修改文字，支持撤销、重做及草稿选区恢复。[v195 验证](reports/ui-source/v195/validation.md)

2026-12-10 **v194 / dev184** 关闭窗口内附件预览后，焦点回到来源面板中的附件按钮。可以继续用 Tab 浏览卡片详情、编辑器或草稿审阅。[v194 验证](reports/ui-source/v194/validation.md)

2026-12-10 **v193 / dev183** 随身听底栏的歌词状态随界面语言更新，曲名和歌词保留原文。窄屏完成同批三首音频与歌词的导入及重启读回。[v193 验证](reports/ui-source/v193/validation.md)

2026-12-10 **v192 / dev182** 合批导入音乐时会跳过空白及超过曲库上限的同名 LRC。同批音频和有效歌词继续保存。[v192 验证](reports/ui-source/v192/validation.md)

2026-12-10 **v191 / dev181** 歌词正文支持键盘全选和复制到本机剪贴板。歌词搜索的歌名和歌手输入框随界面主题显示焦点边线。[v191 验证](reports/ui-source/v191/validation.md)

2026-12-10 **v190 / dev180** GIF 和视频画布会随播放刷新液体玻璃折射，覆盖全局画布及其上方的共用弹窗。遮罩保留边缘淡出的透明度，修复动态折射内圈多出的一道暗线。[v190 验证](reports/ui-source/v190/validation.md)

2026-12-10 **v189 / dev179** 草稿、待办改名、附件预览、歌词和外观等液体玻璃弹窗按层采样其下方画面。关闭改名弹窗后，等界面更新再把键盘焦点交回原待办按钮。[v189 验证](reports/ui-source/v189/validation.md)

2026-12-10 **v188 / dev178** 卡片详情和编辑器的液体玻璃在弹窗就位后采样工作台背景，按 Flutter 的 9 vp 深度折射边缘，再应用原有的模糊与底色。边光和折射共用指针与按压状态。[v188 验证](reports/ui-source/v188/validation.md)

2026-12-10 **v187 / dev177** 全局液体玻璃画布按 Flutter 的边缘采样公式弯折静态背景，保留中央图像的位置。支持光晕、纸感和加载完成的图片，沿用原有的背景模糊和边光。[v187 验证](reports/ui-source/v187/validation.md)

2026-12-10 **v186 / dev176** 玻璃面板按屏幕密度换算 Flutter 的模糊强度。工作台、卡片、设置与弹窗使用同一换算，纹理经过面板后更接近 Flutter 的模糊范围。[v186 验证](reports/ui-source/v186/validation.md)

2026-12-10 **v185 / dev175** 卡片文本和新卡待办支持从当前光标选到文档首尾。按 `Ctrl+Shift+Home/End`，或关闭 Num Lock 后使用小键盘 7/1，再输入即可替换选区。[v185 验证](reports/ui-source/v185/validation.md)

2026-12-10 **v184 / dev174** 共用玻璃面板按 Flutter 的圆角轮廓和阴影偏移绘制，使用原生画笔保留样式的普通模糊、外侧模糊及硬阴影。[v184 验证](reports/ui-source/v184/validation.md)

2026-12-10 **v183 / dev173** 富文本粘贴按 Windows HTML 剪贴板的片段边界生成正文，保留选中单元格的表格结构和完整的 HTML 原件。偏移无效时沿用纯文本回退。[v183 验证](reports/ui-source/v183/validation.md)

2026-12-10 **v182 / dev172** 待办改名使用独立对话框，自动聚焦当前任务。已保存卡片的待办输入可用 Enter 添加，键盘聚焦时保持软键盘收起。[v182 验证](reports/ui-source/v182/validation.md)

2026-12-10 **v181 / dev171** 卡片编辑器在保存待办后接续该操作产生的新修订，可以继续编辑同一张卡。已保留的草稿沿用原 ID，继续保留输入和附件。[v181 验证](reports/ui-source/v181/validation.md)

2026-12-10 **v180 / dev170** 卡片详情和编辑器的待办行显示改名、上移、下移和移除。勾选框随界面风格变化，打开改名后键盘焦点进入输入框。[v180 验证](reports/ui-source/v180/validation.md)

2026-12-10 **v179 / dev169** 卡片详情和编辑器预览采用 Flutter 的 Markdown 列表缩进。续段、嵌套列表与引用沿同一层级排版，代码从代码块左侧开始显示。[v179 验证](reports/ui-source/v179/validation.md)

2026-12-09 **v178 / dev168** 从 Markdown 预览全选复制并粘贴到卡片正文时，跨行代码保持为代码块，草稿继续保留原始 HTML 附件。[v178 验证](reports/ui-source/v178/validation.md)

2026-12-04 **v177 / dev167** 编辑器预览和卡片详情按 Markdown 原文的层级显示引用。同一引用共用一条边线和一块底色，嵌套引用缩进，引用内的列表与代码留在所属区域。[v177 验证](reports/ui-source/v177/validation.md)

2026-12-04 **v176 / dev166** 工作台菜单打开后即可用方向键选择。排序和阶段先聚焦当前选项，恢复和卡片操作从首个可用条目开始。[v176 验证](reports/ui-source/v176/validation.md)

2026-12-04 **v175 / dev165** 工作台和弹窗的键盘焦点跟随当前主题。编辑器标题与实验字段使用一道主题焦点边线，按 Esc 关闭工作台的恢复面板后可继续从原按钮导航。[v175 验证](reports/ui-source/v175/validation.md)

2026-12-04 **v174 / dev164** 外观设置的风格、玻璃、色调和画布可用键盘选择。主题插件入口纳入风格列表，侧栏优先显示名称和说明，完整设置在空间足够时显示风格样片。[v174 验证](reports/ui-source/v174/validation.md)

2026-12-04 **v173 / dev163** 编辑器可用 `Ctrl+V` 粘贴普通文字、富文本和附件。正文和待办替换选区后，可从插入位置继续输入。粘贴文件时仍逐项保留可读内容。[v173 验证](reports/ui-source/v173/validation.md)

2026-12-04 **v172 / dev162** 从剪贴板粘贴文件时，同内容、不同名的文件分别保存为附件。个别文件打不开时，仍可导入其余可读文件和文字。正文工具栏显示当前粘贴目标。[v172 验证](reports/ui-source/v172/validation.md)

2026-12-04 **v171 / dev161** 视频附件全屏铺满窗口，系统返回和播放器内按钮均可返回原预览。播放视频时保持屏幕唤醒，暂停、关闭预览、进入后台与播放结束后恢复系统息屏策略。[v171 验证](reports/ui-source/v171/validation.md)

2026-12-04 **v170 / dev160** 玻璃边光浮层允许操作下方控件，恢复图片预览的缩放按钮和双指手势。快速双指缩放松手时，画面围绕双指中心继续减速。[v170 验证](reports/ui-source/v170/validation.md)

2026-12-04 **v169 / dev159** 批量关联可浏览文件或直接选择系统音频。空曲库的首批关联包含 Windows 上次选中的曲目时，随身听恢复该选曲。[v169 验证](reports/ui-source/v169/validation.md)

2026-12-04 **v168 / dev158** 导入 Windows 曲单后，可以在随身听一次选择多份原音频，按完整文件名批量关联。重名曲目继续支持逐首关联。[v168 验证](reports/ui-source/v168/validation.md)

2026-12-04 **v167 / dev157** 从 Windows 备份恢复随身听的曲单和歌词设置。在播放列表为曲目关联原音频后，可以按原曲单顺序播放并查看已保存的歌词。[v167 验证](reports/ui-source/v167/validation.md)

2026-12-04 **v166 / dev156** 修正液体玻璃编辑器外侧的亮线。草稿、色彩罗盘和其他共用弹窗的边光随面板边缘绘制。[v166 验证](reports/ui-source/v166/validation.md)

2026-12-04 **v165 / dev155** 只粘贴图片时保留正文选区中的文字，图片附在正文末尾。正文空间不足时，图片仍保留在附件中。[v165 验证](reports/ui-source/v165/validation.md)

2026-12-04 **v164 / dev154** 内容库备份会带上备份时已确认的工作台外观。恢复副本后，可继续独立调整主题、组件材质和布局。[v164 验证](reports/ui-source/v164/validation.md)

2026-12-04 **v163 / dev153** Windows 备份中的工作台外观可随资料库迁入，包括主题、组件材质、两侧面板布局、语言和系统字体名称。迁入后在该资料库内调整的外观会独立保存。[v163 验证](reports/ui-source/v163/validation.md)

2026-12-04 **v162 / dev152** 导入 Windows 备份后，可在「草稿历史」查看已停用和已归档的草稿。历史导出包含正文、原草稿身份和附件记录。[v162 验证](reports/ui-source/v162/validation.md)

2026-12-04 **v161 / dev151** 卡片正文自动识别网址和邮箱链接。Markdown 长代码行保持原有换行，可左右滚动查看和完整复制。[v161 验证](reports/ui-source/v161/validation.md)

2026-12-04 **v160 / dev150** M4V 和更多音频格式可进入附件预览，已保存的同类附件升级后也可直接预览。内置播放器解码失败时，可请求用系统默认应用打开。[v160 验证](reports/ui-source/v160/validation.md)

2026-12-04 **v159 / dev149** 卡片详情和 Markdown 预览可跨段拖选或全选正文，系统复制按显示顺序包括表格和长文。[v159 验证](reports/ui-source/v159/validation.md)

2026-12-04 **v158 / dev148** 组件材质页按 Flutter 布置预览、材质来源和应用按钮，并用可键盘操作的选项切换玻璃样式。选择超透、液体玻璃和磨砂会应用对应预设。[v158 验证](reports/ui-source/v158/validation.md)

2026-12-04 **v157 / dev147** 透明画布可独立预览和应用染色。组件材质可分别恢复主题染色和圆角，圆角继承后随主题调整。[v157 验证](reports/ui-source/v157/validation.md)

2026-12-04 **v156 / dev146** 主题色、纯色背景和组件材质在当前界面上打开色彩罗盘。支持拖动选色、明度、HEX 预览和应用。明度降到零后可找回原色相，取消会还原主题预览。[v156 验证](reports/ui-source/v156/validation.md)

2026-12-04 **v155 / dev145** Tab 可聚焦卡片标题，Enter 或空格打开详情。关闭详情会回到原卡片。搜索框中用 Ctrl+N 新建卡片，关闭编辑器后可继续搜索。[v155 验证](reports/ui-source/v155/validation.md)

2026-12-04 **v154 / dev144** 图片、音频和视频预览按实际空间布置。长文件名下保留缩放和关闭入口，矮窗口的播放按钮放在进度条下方。[v154 验证](reports/ui-source/v154/validation.md)

2026-12-04 **v153 / dev143** 从系统剪贴板粘贴到正文时，无法转换的表格 XML 会作为附件保留，正文采用可用的 HTML 或其他文字格式。HTML 中的标题、表格和内嵌图片可一同进入草稿。[v153 验证](reports/ui-source/v153/validation.md)

2026-12-04 **v152 / dev142** 软键盘弹起时，工作台按键盘上方的可用高度布置编辑器。窄屏可继续编辑正文并直接保留草稿，重启后可读回输入。[v152 验证](reports/ui-source/v152/validation.md)

2026-12-04 **v151 / dev141** 卡片详情、草稿审阅和编辑器按标题及操作区的实际高度分配正文空间。详情标题换行时，正文仍可滚动，底部操作完整显示。[v151 验证](reports/ui-source/v151/validation.md)

2026-12-04 **v150 / dev140** 正文、实验假设和观察可在恢复草稿后还原光标与选区。输入只作用于恢复的位置，切换正文预览后也可继续在同一范围编辑。[v150 验证](reports/ui-source/v150/validation.md)

2026-12-04 **v149 / dev139** 工作台、详情和其他共用玻璃面板的外阴影随换肤过渡。切到粗野主义时，深色外沿逐步成形。[v149 验证](reports/ui-source/v149/validation.md)

2026-12-04 **v148 / dev138** 搜索框、随身听和共用输入框的凹陷描边随界面风格过渡。切换到粗野主义时，搜索框的深色边线逐步加深。[v148 验证](reports/ui-source/v148/validation.md)

2026-12-04 **v147 / dev137** 切换界面风格或调整圆角时，玻璃面板、阴影轮廓和液体边光一起过渡。详情和草稿弹窗使用相同的圆角规则。[v147 验证](reports/ui-source/v147/validation.md)

2026-12-04 **v146 / dev136** 工作台的分区、排序、阶段和卡片菜单打开时会接管键盘操作。关闭菜单后可继续使用搜索和新建快捷键。[v146 验证](reports/ui-source/v146/validation.md)

2026-12-04 **v145 / dev135** 在待核对编辑中保留较新草稿后，可直接查看对应交接，并返回原核对详情。交接详情可分别查看及复制分类和项目阶段。[v145 验证](reports/ui-source/v145/validation.md)

2026-12-04 **v144 / dev134** 工作台的恢复菜单可直达保留的草稿、待核对编辑、附件放弃决定和草稿交接恢复。[v144 验证](reports/ui-source/v144/validation.md)

2026-12-04 **v143 / dev133** 分类和项目阶段菜单可用键盘选择。Esc 和系统返回先关闭下拉菜单，卡片详情或编辑器保留当前内容。[v143 验证](reports/ui-source/v143/validation.md)

2026-12-04 **v142 / dev132** 卡片详情和新建编辑器的分类采用浮动标签与整行下拉区。卡片的项目阶段与两项保存操作集中在待办区域。[v142 验证](reports/ui-source/v142/validation.md)

2026-12-04 **v141 / dev131** 恢复草稿后，标题可还原保存的光标位置和选区。按 Tab 进入标题后，可直接在原位置输入或替换原选区。[v141 验证](reports/ui-source/v141/validation.md)

2026-12-04 **v140 / dev130** 弹窗打开时，Tab 和 Shift+Tab 在最上层弹窗内移动。Esc 逐层返回，关闭最后一层后工作台恢复键盘操作。[v140 验证](reports/ui-source/v140/validation.md)

2026-12-03 **v139 / dev129** 新建灵感、`Ctrl+N` 和首次编辑卡片会自动聚焦标题。恢复草稿时，编辑器保留原有输入并等待用户选择字段。[v139 验证](reports/ui-source/v139/validation.md)

2026-12-03 **v138 / dev128** 卡片详情新增「问 Codex」，可直接把当前卡片加入会话引用。详情底部的主要操作按 Flutter 顺序排列。[v138 验证](reports/ui-source/v138/validation.md)

2026-12-03 **v137 / dev127** 修复空白正文首次粘贴 TSV 被拒绝的问题。粘贴后可保留 Markdown 表格和原始附件。[v137 验证](reports/ui-source/v137/validation.md)

2026-12-03 **v136 / dev126** 正文输入框的系统粘贴接入表格转换。粘贴 TSV 时，Markdown 插入当前选区，原始 TSV 随草稿保留。[v136 验证](reports/ui-source/v136/validation.md)

2026-12-03 **v135 / dev125** 编辑器标题、实验字段及 Codex 的常用输入框采用 Flutter 的主题填色、边线与凹陷，焦点样式随输入框更新。滚动或输入框伸缩时，描边限制在各自的边界内。[v135 验证](reports/ui-source/v135/validation.md)

2026-12-03 **v134 / dev124** Codex 的「拆解为待办」也可以在原卡草稿中审阅。建议以勾选清单追加到正文，原有待办和完成状态保留。原卡已变更或已有编辑草稿时，会话中会说明原因。[v134 验证](reports/ui-source/v134/validation.md)

2026-12-03 **v133 / dev123** Codex 的卡片引用列表可以搜索并滚动浏览全部匹配项。点选时读取卡片的当前版本，已引用的卡片会从结果中隐藏。[v133 验证](reports/ui-source/v133/validation.md)

2026-12-03 **v132 / dev122** 工作台、设置和弹层的玻璃底色、普通边线与液体边光使用同一次材质过渡。快速切换时从当前画面接续。[v132 验证](reports/ui-source/v132/validation.md)

2026-12-03 **v131 / dev121** 参照 Flutter 的内容保护与启动恢复页调整布局。资料库选择、备份与恢复各有独立入口，页面直接说明不同备份文件的用途与密钥要求。[v131 验证](reports/ui-source/v131/validation.md)

2026-12-03 **v130 / dev120**「导入 Windows 备份」可恢复未完成的草稿及附件。原卡片仍与编辑基准一致时可继续编辑。基准冲突的草稿可作为独立副本恢复。[v130 验证](reports/ui-source/v130/validation.md)

2026-12-03 **v129 / dev119**「内容保护」可从 Windows 的 `.morrowbackup` 导入已保存卡片。卡片、待办与附件进入独立的鸿蒙资料库，并从导入时开始使用本机内容保护。[v129 验证](reports/ui-source/v129/validation.md)

2026-12-03 **v128 / dev118**「内容保护」可以新建并选择多个资料库。启动时找不到所选库，可以从恢复页打开另一套资料库。原库及已登记的恢复副本可在列表中再次选用。[v128 验证](reports/ui-source/v128/validation.md)

2026-12-03 **v127 / dev117**「内容保护」支持备份内容库与保护文件。恢复会创建独立副本，重启后打开所选资料库，可从设置切回上一个资料库。[v127 验证](reports/ui-source/v127/validation.md)

2026-12-03 **v126 / dev116** 新内容库启用审计封存，由系统密钥保护本库的签名身份。已有内容库可在「内容保护」中确认启用，重新打开应用后开始封存。[v126 验证](reports/ui-source/v126/validation.md)

2026-12-03 **v125 / dev115** Codex 读取扫描版 PDF 时，可在支持的鸿蒙设备上取得本机识别的文字，同时保留原有的页图和页码。[v125 验证](reports/ui-source/v125/validation.md)

2026-12-03 **v124 / dev114** Codex 输入区增加可移除的卡片引用和操作标签，输入框随草稿增长。`Ctrl+Enter` 打开发送确认，已有会话切换连接或模型时会明确提示。[v124 验证](reports/ui-source/v124/validation.md)

2026-12-03 **v123 / dev113** Codex 按需加载打开的会话问答。单个会话的问答读失败时可在原处重试，其他会话和已保存的草稿仍可使用。[v123 验证](reports/ui-source/v123/validation.md)

2026-12-03 **v122 / dev112** Codex 按轮保存会话历史。生成回答时可以切换会话继续写草稿，回答仍回到原会话。进程中断后可回看最近保存的文字。[v122 验证](reports/ui-source/v122/validation.md)

2026-12-03 **v121 / dev111** Codex 的「模型连接」可直接填写服务地址、接口格式、模型名和可选 API Key。新连接可在弹窗内复核并批准，也可选择已有端点。[v121 验证](reports/ui-source/v121/validation.md)

2026-12-03 **v120 / dev110** Codex 可以在输入栏为每个会话选择模型。打开选择器时会从允许读取模型列表的 API 端点加载模型，也可使用已保存的模型或手动输入 ID。[v120 验证](reports/ui-source/v120/validation.md)

2026-12-03 **v119 / dev109** Codex 支持展开编辑长文、回看完整问题和复制回答原文。完成的回答显示 Markdown，停止生成后保留已收到的文字。[v119 验证](reports/ui-source/v119/validation.md)

2026-12-03 **v118 / dev108** Codex 新增会话重命名、归档、恢复和删除。未发送的输入和操作选项随会话保存，切换或重启后可继续。[v118 验证](reports/ui-source/v118/validation.md)

2026-12-03 **v117 / dev107** 宽屏可以把工作台卡片拖到右栏，直接在 Codex 会话中添加引用。右栏可在外观和 Codex 之间切换，重启后恢复上次选中的面板。[v117 验证](reports/ui-source/v117/validation.md)

2026-12-03 **v116 / dev106** 界面语言新增「跟随系统」，也可以手动选择九种语言。草稿入口、删除确认、预览提示及主题和小事清单设置随语言更新。[v116 验证](reports/ui-source/v116/validation.md)

2026-12-03 **v115 / dev105** Codex 引用的 PDF 可在缺少 PDFKit 的设备上通过 Rust 读取所选页的文字层和页图像。扫描页可作为图片交给支持视觉输入的模型。[v115 验证](reports/ui-source/v115/validation.md)

2026-12-03 **v114 / dev104** Codex 卡片助手可按需读取已引用卡片的附件。支持分页读取文本、Office 文档及传送图片。PDF 页预览需要设备提供 PDFKit。发送确认会说明附件读取范围。[v114 验证](reports/ui-source/v114/validation.md)

2026-12-03 **v113 / dev103** 工作台新增 Codex 卡片助手。宽屏在右侧显示，窄屏使用弹层。可以从获批模型端点提问、引用卡片并把完整回答带入编辑器审阅。[v113 验证](reports/ui-source/v113/validation.md)

2026-12-03 **v112 / dev102** 卡片移入回收站后，工作台提示已删除的标题，并在 8 秒期限内提供「撤销」。撤销后原卡片回到列表。[v112 验证](reports/ui-source/v112/validation.md)

2026-12-03 **v111 / dev101** 点按普通附件会按系统默认方式打开。附件行保留系统预览和另存入口，结束查看后可清理本次用于打开的副本。[v111 验证](reports/ui-source/v111/validation.md)

2026-12-03 **v110 / dev100** 发布审批被拒后，服务管理保留已输入的监听地址。服务运行页随发布审批、端点和凭据状态刷新，已失效的端点不能继续用于启动。[v110 验证](reports/ui-source/v110/validation.md)

2026-12-03 **v109 / dev99**「服务运行」可保存、替换、选择及停用 HUKS 保护的 TLS 身份。应用重启后可选择所保存的身份启动 HTTPS。[v109 验证](reports/ui-source/v109/validation.md)

2026-12-03 **v108 / dev98**「服务运行」可选择插件已获批准的出站 HTTP 端点。启动前核对地址和方法，运行页显示当次绑定的端点。[v108 验证](reports/ui-source/v108/validation.md)

2026-12-03 **v107 / dev97**「服务运行」随原生状态刷新证书配对、监听地址、任务计数和停止确认。文件读取错误在面板开头显示。[v107 验证](reports/ui-source/v107/validation.md)

2026-12-03 **v106 / dev96**「网络与文件访问」新增「服务运行」。可按已审批的地址与路径启动有限期服务，观察绑定结果和配额，停止并确认结束。HTTPS 使用系统选择的证书和私钥。[v106 验证](reports/ui-source/v106/validation.md)

2026-12-03 **v105 / dev95**「网络与文件访问」新增「服务管理」。可签发和轮换访问令牌，配置插件服务及卡片权限范围，并审批监听地址与请求路径。[v105 验证](reports/ui-source/v105/validation.md)

2026-12-03 **v104 / dev94** 修复绑定 OAuth 账号的端点未出现在 HTTP 任务列表的问题。[v104 验证](reports/ui-source/v104/validation.md)

2026-12-03 **v103 / dev93**「网络与文件访问」新增 OAuth 账号。批准服务后，可通过浏览器登录，管理令牌并把账号绑定到获批的 HTTP 端点。[v103 验证](reports/ui-source/v103/validation.md)

2026-12-03 **v102 / dev92** 接入 Windows 文件变更计划、内容和回执格式，验证计划的保存、重启读回及取消。模拟器共享目录的原子发布能力仍待解决。[v102 验证](reports/ui-source/v102/validation.md)

2026-12-03 **v101 / dev91**「网络与文件访问」新增「目录变化观察」。批准列出文件和观察目录后，逐次选择文件夹，查看直属条目的观察回执并确认结束。[v101 验证](reports/ui-source/v101/validation.md)

2026-12-03 **v100 / dev90**「插件管理」新增「卡片任务」。支持新建、编辑、分段读取插件内容以及查询操作结果。复核窗口显示将提交的内容，确认后执行一次并显示回执。[v100 验证](reports/ui-source/v100/validation.md)

2026-12-03 **v99 / dev89**「网络与文件访问」新增「目录读取」。使用系统选择器选取文件夹，已批准的目录插件可分页读取直属条目的名称、类型和大小。[v99 验证](reports/ui-source/v99/validation.md)

2026-12-03 **v98 / dev88**「网络与文件访问」新增「文件读取与校验」。从系统选择器选取文件，由获批插件分块读取，查看校验进度、SHA-256 和前 64 字节预览。[v98 验证](reports/ui-source/v98/validation.md)

2026-12-03 **v97 / dev87**「网络与文件访问」新增 API 凭据。可创建、替换、停用受鸿蒙密钥库保护的请求头凭据，并将其绑定到获批的 API 端点。[v97 验证](reports/ui-source/v97/validation.md)

2026-12-03 **v96 / dev86** HTTP 任务在请求运行中显示 SSE 文本预览。完整响应继续通过任务结果读取，可核对状态、响应头与正文。[v96 验证](reports/ui-source/v96/validation.md)

2026-12-03 **v95 / dev85**「网络与文件访问」新增 HTTP 任务。可用原版 Windows HTTP 转发插件向已批准端点发送单次请求，查看状态、取消、读取响应和确认结束。[v95 验证](reports/ui-source/v95/validation.md)

2026-12-03 **v94 / dev84** 设置新增「网络与文件访问」。可逐项保存插件权限，为获批的插件版本创建、替换和停用 API 端点批准。[v94 验证](reports/ui-source/v94/validation.md)

2026-12-02 **v93 / dev83** 卡片插件任务支持「转换正文」。先查看当前正文和插件结果，再取消或确认替换。宽屏并排核对，窄屏上下排列。[v93 验证](reports/ui-source/v93/validation.md)

2026-12-02 **v92 / dev82** 卡片详情增加「插件任务」。已批准的 Windows SDK 插件可对选定卡片读取摘要、内容或附件，执行改名并核对操作结果。[v92 验证](reports/ui-source/v92/validation.md)

2026-12-02 **v88 / dev78**「插件管理」可预览、导入、启停和移除 Windows 同格式的转换插件。工具支持文本和本地文件输入，结果可查看文本或十六进制预览。[v88 验证](reports/ui-source/v88/validation.md)

2026-12-02 **v87 / dev77** 空间外观支持导入、启用、停用和移除 Windows 同格式主题插件。启用后应用主题配色、概览插画和题词，材质与背景可独立切换。[v87 验证](reports/ui-source/v87/validation.md)

2026-12-02 **v86 / dev76** 随身听可导入 NCM、QMC、KWM 等音频容器。单文件与文件夹导入共用解码路径，并保留与原文件同名的歌词。[v86 验证](reports/ui-source/v86/validation.md)

2026-12-02 **v85 / dev75** 修复玻璃面板阴影在外侧形成的硬直线。概览、搜索、分区摘要、卡片详情和草稿弹层通过宽窄屏对照。[v85 验证](reports/ui-source/v85/validation.md)

2026-12-02 **v84 / dev74** 草稿列表新增「待核对编辑」，可区分待继续、已提交和内容冲突。继续原保存、核对结果或放弃旧请求时，保留较新的草稿输入。[v84 验证](reports/ui-source/v84/validation.md)

2026-12-02 **v83 / dev73**「草稿交接恢复」可查看中断时已保存的原始内容，按当前状态建立后继草稿、停用原草稿或完成交接。尚未建立后继草稿的交接可以取消。[v83 验证](reports/ui-source/v83/validation.md)

2026-12-02 **v82 / dev72** 草稿列表新增「草稿历史」，可只读查看已停用和已归档的草稿，通过系统选择器导出 JSON，并把符合条件的记录移入归档额度。[v82 验证](reports/ui-source/v82/validation.md)

2026-12-02 **v81 / dev71** 草稿列表和编辑器可打开「核对附件放弃决定」。中断后能继续或取消原请求，重启后仍可查看已完成和已取消的结果。[v81 验证](reports/ui-source/v81/validation.md)

2026-12-02 **v80 / dev70** 点击保留的草稿可先查看完整正文、分类、阶段和附件。回顾页支持预览与另存附件、导出草稿及恢复编辑。[v80 验证](reports/ui-source/v80/validation.md)

2026-12-02 **v79 / dev69** 保留的草稿可通过系统选择器导出为 ZIP，包含原始输入、附件原件和校验清单。[v79 验证](reports/ui-source/v79/validation.md)

2026-12-02 **v78 / dev68** 随身听自动切歌后，已打开的歌词查找仍可为原曲目选择歌词。保存前核对原曲目和已有歌词。[v78 验证](reports/ui-source/v78/validation.md)

2026-12-02 **v77 / dev67** 随身听的歌词全文和查找窗口使用统一的工作台弹窗。搜索区域随软键盘收缩，底部保留取消和搜索操作。[v77 验证](reports/ui-source/v77/validation.md)

2026-12-02 **v76 / dev66** 图片、音频和视频附件使用统一的预览弹窗。标题、玻璃底色和关闭操作按 Windows Flutter 源码对齐，保留图片缩放、进度拖动和视频全屏。[v76 验证](reports/ui-source/v76/validation.md)

2026-12-02 **v75 / dev65** 附件图片预览支持围绕鼠标位置滚轮缩放，快速拖动释放后按惯性平移。窄屏和宽屏模拟器验证了缩放、双指手势、复位和重新打开。[v75 验证](reports/ui-source/v75/validation.md)

2026-12-02 **v74 / dev64** 随身听播放列表新增「导入音乐文件夹」。通过系统选择器授权后，导入目录中的音乐并匹配同名 LRC，继续沿用原曲库和导入恢复流程。[v74 验证](reports/ui-source/v74/validation.md)

2026-12-02 **v73 / dev63** 实验编号与卡片菜单使用当前可见列表中的同一位置。宽屏独立测试库验证项目单双列切换、跨列拖动、列间取消和重启后顺序。[v73 验证](reports/ui-source/v73/validation.md)

2026-12-02 **v72 / dev62** 对齐工作台卡片的整卡拖拽与项目预览。卡片内的「⋯」保留触屏菜单，项目阶段用文字和箭头打开。固定页脚留出独立空间，快捷记录在其上方滚动。[v72 验证](reports/ui-source/v72/validation.md)

2026-12-02 **v71 / dev61** 工作台按卡片首次保存顺序显示「最近添加」。旧卡片、重启后的卡片及收藏状态更新后的卡片均使用同一排序依据。[v71 验证](reports/ui-source/v71/validation.md)

2026-12-02 **v70 / dev60** 在「已收藏」里新建或快捷记录时，卡片保存后直接进入收藏。保留的新建草稿重启后也会沿用创建时的收藏选择。[v70 验证](reports/ui-source/v70/validation.md)

2026-12-02 **v69 / dev59** 对齐 Flutter 新建项目与已有卡片改分类时的阶段规则。分类和阶段选项跟随界面语言，实验字段加上常驻标签，附件排在正文和分类之后。[v69 验证](reports/ui-source/v69/validation.md)

2026-12-02 **v68 / dev58** 正文输入随行数扩展，预览按内容调整高度。窄屏切换时保留正文控件，宽屏编辑和预览并列。[v68 验证](reports/ui-source/v68/validation.md)

2026-12-02 **v67 / dev57** 新建卡片的待办支持拖动预览、插入线和边缘滚动。修复待办输入被旧行文字覆盖的问题。[v67 验证](reports/ui-source/v67/validation.md)

2026-12-02 **v66 / dev56** 已保存卡片的待办支持长按跨屏排序。详情和编辑器在拖动时显示任务预览与插入线，松手后按原任务身份保存。[v66 验证](reports/ui-source/v66/validation.md)

2026-12-02 **v65 / dev55** 卡片详情和编辑器补齐 Markdown 表格、正文图片顺序与附件操作。表格行按最高单元格对齐，附件名称可直接进入预览。[v65 验证](reports/ui-source/v65/validation.md)

2026-12-02 **v64 / dev54** 工作台分批读取同一数据库快照，保存或收藏后只回读对应卡片。卡片读取与排序的上限从 256 提高到 10,000，查询沿用原有 Rust 筛选和排序规则。[v64 验证](reports/ui-source/v64/validation.md)

2026-12-02 **v63 / dev53** 工作台等输入法确认文字后再查询。筛选按钮按空间换行，排序菜单移到右侧并标记当前选项。搜索框可直接清空关键词，空结果页可返回概览并重置筛选。[v63 验证](reports/ui-source/v63/validation.md)

2026-12-02 **v62 / dev52** 工作台卡片显示附件数量和首个文件名。收藏卡片用第一张图片或 GIF 作缩略图。文件导入按钮接收面板内点按，弹层边缘外仍可点击关闭。[v62 验证](reports/ui-source/v62/validation.md)

2026-12-02 **v61 / dev51** 工作台拖动卡片时显示前后插入线。拖到列表边缘会自动滚动，松手后按落点保存当前分区顺序。[v61 验证](reports/ui-source/v61/validation.md)

2026-12-02 **v60 / dev50** 卡片详情可直接添加、改名、排序和移除待办。选好阶段后可单独修改阶段，也可一次提交全部完成和阶段变更。[v60 验证](reports/ui-source/v60/validation.md)

2026-12-02 **v59 / dev49** 随身听补齐播放列表曲目菜单、展开过渡和七种风格的进度条。点按曲目直接播放，右键或长按可排序、播放或移除曲目。[v59 验证](reports/ui-source/v59/validation.md)

2026-12-02 **v58 / dev48** 随身听支持把音频和同名 LRC 一起导入。可在系统选择器中同时选取，或从播放列表依次选择两个文件。外置歌词随曲目保存，优先于内嵌歌词和在线补全。[v58 验证](reports/ui-source/v58/validation.md)

2026-12-02 **v57 / dev47** 随身听可从当前封面或播放列表选择歌曲封面。封面原件由共用图片仓库保存，曲库按歌曲恢复对应图片。[v57 验证](reports/ui-source/v57/validation.md)

2026-12-02 **v56 / dev46** 随身听可按歌名和歌手查询 LRCLIB，查看候选版本并保存歌词。开启自动补全时，Rust 为缺少歌词的曲目匹配候选。[v56 验证](reports/ui-source/v56/validation.md)

2026-12-02 **v55 / dev45** 随身听导入时读取曲名、歌手和内嵌歌词。标签与曲目一起保存，仍可手动导入 LRC 替换歌词。[v55 验证](reports/ui-source/v55/validation.md)

2026-12-02 **v54 / dev44** 对齐磨砂、超透与液体玻璃之间的 360 毫秒过渡。快速切回时沿用当前玻璃颜色、模糊和光边强度。[v54 验证](reports/ui-source/v54/validation.md)

2026-12-02 **v53 / dev43** 玻璃面板的外部阴影按 Windows 设计裁剪到边界外 6 vp。已在宽屏六个工作台分区和窄屏概览、详情与设置复查。[v53 验证](reports/ui-source/v53/validation.md)

2026-12-02 **v52 / dev42** 外观设置、组件材质和色彩罗盘的滑块使用 Flutter 的七种风格。拖动时实时预览，全局设置在松手后保存。[v52 验证](reports/ui-source/v52/validation.md)

2026-12-02 **v51 / dev41** 详情、编辑器和网络素材弹层补齐 Windows 版的淡入淡出和缩放。编辑器完成退出时收起软键盘，返回工作台后可以继续打开已保留的草稿。[v51 验证](reports/ui-source/v51/validation.md)

2026-12-02 **v50 / dev40** 详情、编辑器和网络素材弹层共用 Windows 版的玻璃样式和标题区。标题框随焦点改变颜色，三个弹层均可通过 Esc 关闭。[v50 验证](reports/ui-source/v50/validation.md)

2026-12-02 **v49 / dev39** 工作台和设置共用的液体玻璃画布补齐内部色调与模糊层。默认画布的光晕跟随主题，宽屏概览的环形插图使用连续渐变。[v49 验证](reports/ui-source/v49/validation.md)

2026-12-02 **v48 / dev38** 液体玻璃的亮边随指针移动，按下时短暂增强。使用纯色画布时，草稿、详情和编辑器弹层沿用画布底色。[v48 验证](reports/ui-source/v48/validation.md)

2026-12-02 **v47 / dev37** 宽屏侧栏和外观面板按 Windows 工作台的方式收放，保留面板滚动位置，并在应用重启后恢复展开状态。[v47 验证](reports/ui-source/v47/validation.md)

2026-12-02 **v46 / dev36** 侧栏和底栏提示按顺序轮换。组件设置可编辑提示和小事清单，支持调整顺序与恢复默认。小事改名和排序时保留完成标记。[v46 验证](reports/ui-source/v46/validation.md)

2026-12-02 **v45 / dev35** 灵感收件箱、小项目、实验室、收藏和回收站可分别设置摘要材质。收藏摘要新增附件计数，未单独配置的分区继续使用旧版共享材质。[v45 验证](reports/ui-source/v45/validation.md)

2026-12-02 **v44 / dev34** 补齐工作台与设置之间的画布过渡，并保留两边的滚动位置。正文编辑区去掉重复内框，编辑和阅读区域隐藏多余的滚动条。[v44 验证](reports/ui-source/v44/validation.md)

2026-12-02 **v43 / dev33** 快捷记录支持发送按钮、回车和右键菜单直接建卡。保存确认后清空当次输入与查询，项目、实验及收藏沿用 Flutter 的新建规则。[v43 验证](reports/ui-source/v43/validation.md)

2026-12-02 **v42 / dev32** 补齐组件与卡片的右键和键盘菜单。组件可直接打开独立材质设置，返回时回到原工作台分区或设置首页。[v42 验证](reports/ui-source/v42/validation.md)

2026-12-01 **v41 / dev31** 接通工作台快捷键。Ctrl+K 聚焦搜索，Ctrl+N 新建想法并聚焦标题，Esc 从设置子页返回工作台。三个入口均在 API26 x86_64 模拟器验证。[v41 验证](reports/ui-source/v41/validation.md)

2026-12-01 **v40 / dev30** 为本地与网络 GIF 加入暂停和继续。暂停保留当前帧，重开后恢复已保存的播放状态。纹理播放接入系统减弱动效接口，模拟器开关联动仍待解决。[v40 验证](reports/ui-source/v40/validation.md)

2026-12-01 **v39 / dev29** 在空间外观的「纹理」设置中加入「网络采集」。粘贴图片、GIF 或视频直链后可选择素材类型，应用会保存链接并在重开时恢复。[v39 验证](reports/ui-source/v39/validation.md)

2026-12-01 **v38 / dev28** 为纹理视频加入背景声音开关。视频默认静音，开启声音前会暂停随身听。API26 x86_64 模拟器核对了渲染、音量及播放状态，1313 项回归通过。[v38 验证](reports/ui-source/v38/validation.md)

2026-12-01 **v37 / dev27** 接通本地纹理导入与恢复，并实测 PNG、GIF 和 MP4。[v37 验证](reports/ui-source/v37/validation.md)

2026-12-01 **v36 / dev26** 按 Flutter 源码对齐玻璃边线和面板外部光影。API26 x86_64 模拟器对照了首页、设置、卡片详情和编辑器。1303 项回归检查通过。[v36 验证](reports/ui-source/v36/validation.md)

2026-12-01 **v35 / dev25** 修复随身听播放时图标不切换的问题，跳转进度以系统播放器回报的位置为准。API26 x86_64 模拟器已验证 WAV 播放、暂停和暂停时跳转。1301 项回归检查通过。[v35 验证](reports/ui-source/v35/validation.md)

2026-12-01 **v34 / dev24** 已接通字体设置。可从系统选择器导入 TTF 和 OTF，确认加载后保存，重开应用时重新核验并恢复所选字体。x86_64 模拟器已验证两种格式、缺字回退、坏文件拒绝、取消和恢复默认。1301 项界面逻辑检查、205 项 Rust 检查和 API26 构建通过。[v34 验证](reports/ui-source/v34/validation.md)

以下 v33 及更早记录保留各轮原有的验证范围。

2026-10-09 **v33 当前检查点**：待确认任务在详情和现有卡编辑器均提供“确认已完成 / 确认未完成”，不再由普通勾选框推断方向。决定绑定原卡快照、实际 TaskId、CAS 与页面归属，未知结果保留原请求，迟到或不完整回执不能清除它。外观设置已接入独立 `AppearancePreferences`：读取失败禁写，保留未知 JSON 值的原 literal；保存必须通过原字节核对、put、flush 和准确读回。同 namespace 的跨页面在途调用保持屏障，未知结果须显式核对，再单独保存预览。

发布前完整实际 ETS/tool **1291/1291 PASS，0 fail/skip/cancel**，53 测试文件、171 输入前后一致；完整 API26 **SUCCESS /36.467s**，34 tasks全执行，325复制/368仓库来源精确核对。九语检查改用真实 Flutter 源固定fixture，默认不依赖本地build；12项无build隔离检查PASS，整套53文件的干净clone资格未验。字体导入本轮只有实际源/SDK设计审计，尚未实施。版本 **dev23/1000023**，HAP **31,564,598B /39F2E8A1…**，未签名、未安装。产品源/SDK/HAP保持不变，283 native来源和双ABI静态库精确复用v29，本轮无新Rust构建或测试资格。完整结果见 [v33 验证](reports/ui-source/v33/validation.md)。

本轮设备观察实际安装的是已交付 v32 的 **dev22/1000022**、HAP **06342B5C…**，首页仍显示14张卡、4份草稿。新拟态首页对照确认额外内侧 raised 轮廓消失，搜索保留真实凹陷；七风格首页/设置观察单独记录。该旧包不授予 v33 新任务或外观持久化设备资格，也不证明所有页面未知框线已修复。真实音乐选择/授权/声音/seek/后台/重启、任务原请求重启持久化、全页面像素、第二外侧光阴影、签名/ARM64/protected 与完整 Flutter/Windows 对齐仍 **OPEN**。交付仅 `codex/ArkTsUI`，不并入主线。

以下 v32 及更早段落保留为历史；旧段落中的“当前”、安装状态和资格仅指其当轮范围。最新资格以上述 v33、当前表及验证记录为准。

2026-10-09 **v32 当前检查点**：按 Flutter `Glass` 的普通 depth=0 设计，移除普通面板及候选材质预览叠加的 raised 轮廓；搜索保留设计要求的凹陷，与音乐共用 `RecessedGlassRelief`。搜索使用自己的材质/depth/radius 与 -1 倍数，音乐内层使用全局色盘/depth/radius 与 -0.8 倍数，外层组件材质覆盖仍独立。主阴影按 SDK 物理 px 转换且 `fill=false`，候选预览按自身材质模式绘制。这是源码设计差异的修正候选，**不宣称所有界面未知框线已修复或完整 UI 追平**；第二外侧光阴影及父容器裁剪方案仍 **OPEN**。

完整实际 ETS/tool **1168/1168 PASS，0 fail/skip/cancel**，49 测试文件、156 模型输入前后一致；API26 **SUCCESS /40.621s**，34 tasks 全执行，324 复制/367 仓库输入精确，九项实际产品模块均检查并 emit（含 `RecessedGlassRelief`），四项包内原生库与本次 stripped outputs 核对 PASS。283 native 来源和双 ABI 静态库精确复用 v29，本轮无新 Rust 构建或测试资格。版本 **dev22/1000022**，HAP **31,442,946B /06342B5C…**，unsigned/uninstalled。

本轮实际安装并启动的是上一轮 **dev21/1000021**；DocumentPicker 两次进入 Download 后关闭，未观察到选中文件，尚无已确认的音乐导入或播放证据。该设备观察不授予 dev22 新绘制资格，也不能据此确定提供者缺陷。dev22 全界面/全样式像素、真实声音/seek/后台/重启验收均 **NOT_RUN**；在线歌词、解密、封面、原件 GC/protected、签名/ARM64 与完整 Flutter/Windows 对齐保持 **OPEN**。仅推送 `codex/ArkTsUI`，不并入主线，见 [v32 验证](reports/ui-source/v32/validation.md)。

以下 v31 及更早段落保留为历史；旧段落中的“当前”、设备状态和资格仅指其当轮范围。最新资格以上述 v32、当前表及验证记录为准。

2026-10-09 **v31 当前检查点**：补齐音乐内层七种 Flutter 风格，当前曲目及选中行保持透明，flat 不增加框线；Index 传入实际色盘 surface。完整原导入请求须写入、fsync、关闭全部确认后才派发 Native begin，恢复保留原 IDs/CAS 并显式核对。同一页面的文件选择器往返使用一次性 ticket，返回前台后重读实际曲库；歌词目标变化时保留原目标下的完整原文。

完整实际 ETS/tool **1158/1158 PASS，0 fail/skip/cancel**，48 测试文件、153 输入前后一致；API26 **SUCCESS /33.904s**，34 tasks 全执行，323 复制/366 仓库输入一致，八音乐模块实际检查并 emit，四项包内原生库核对 PASS。283 native 来源和双 ABI 静态库精确复用 v29，本轮没有新 Rust 构建或测试资格。版本 **dev21/1000021**，HAP **31,438,704B /92258D5D…**，unsigned/uninstalled。

新版本设备验收 **NOT_RUN**；现有模拟器已安装上一轮 dev20，旧草稿全文读回和 dev20 启动仅为限定证据。真实 picker/grant、声音/seek/后台/重启、全样式像素与所有界面框线仍待验证；在线歌词、解密、封面、原件 GC/protected 和完整 Flutter/Windows 对齐 **OPEN**。仅推送 `codex/ArkTsUI`，不并入主线，见 [v31 验证](reports/ui-source/v31/validation.md)。

以下 v30 及更早段落均为历史记录；旧段落中的“当前”、设备状态和资格仅指其当轮范围。最新资格以上述 v31 及当前表为准。

2026-10-09 **v30 当前音乐界面检查点**：实际 Index 接入 MusicWorkbench、文件选择与完整原件导入、播放列表/持久选曲、播放/暂停/seek、排序/移除、离线歌词导入/全文弹层及歌词页脚。界面布局依据 Flutter 音乐面板和 little_tips 源码；外层沿用现有组件材质，默认页脚透明。恢复只读取、不创建播放器或自动播放。后台暂停保留原播放器/FD，返回不自动续播；附件媒体须先确认音乐实际暂停。Unknown 不阻止原播放器停音，原导入核对不生成新 ID；未保存全文绑定原曲目，已知部分缓存清理只重试同原对象。

最终实际 ETS/tool **1118/1118 PASS，0 fail/skip/cancel**（47 suite 文件、151 项输入前后一致，29391.5177ms）；完整 API26 **SUCCESS /17.975s**，34/34 tasks 执行，323 复制/366 仓库输入一致；**八音乐模块均在实际产品 entry graph 检查并 emit**，四项包内原生库核对 PASS。Rust/C++ 实现未变，283 项 native 来源和双 ABI 静态库精确复用 v29；本轮不新增 Rust 测试/构建资格。最终 HAP **31,413,203B**，SHA256 `FB81FEF187D11B09E6DEF56B4B20280E68EED4135BD61C260638ED015408BFD1`。

版本 **dev20/1000020**，包 unsigned/uninstalled，当前 HDC target 为空、模拟器进程未运行，设备验收 **NOT_RUN**。实际文件提供者/音频 codec/声音/seek/拖拽/全样式渲染、pre-begin 导入持久恢复、重启后部分清理残留、在线歌词/解密/封面/原件 GC/protected 与完整 Flutter/Windows parity 均 **OPEN**。交付仅 `codex/ArkTsUI`，不并入主线。详见 [v30 验证](reports/ui-source/v30/validation.md)。

以下 v29 及更早内容保留为历史；各轮数字和“当前”只指其当轮范围。本轮资格以上述 v30 摘要、最新表和验证记录为准。

2026-10-09 **v29 历史音乐基础检查点**：实现独立持久曲库、标准本地原件的完整 length/hash FD 导入与导出、歌词读取/定位、持久选择/排序/退役，以及共享 Rust 的纯播放决策。新增实际 MusicLibrary、MusicFiles 和 MusicPlayback/PlatformMusicPlayer 基础，固定原请求与 Unknown 保留；Pending、retained 原件和 Ready 发布属于独立事务。**Index 音乐 UI 尚未接入**，不能据此称音乐产品闭环。

最终实际 ETS/tool **1021/1021 PASS，0 fail/skip/cancel**（43 suite 文件、143 项输入前后一致，32,783.3028ms）；Native default **200 library +3 binary PASS**、20 explicit ignored，音乐子集 8 PASS、13 个真实进程中断边界和实际 Store DTO 导出分别通过。新双 ABI release PASS 并采用，283 项 native 来源；ARM64 **58,110,214B /DD86DF95…**、x64 **56,515,718B /E9C66A49…**。最终完整 API26 **SUCCESS /30.098s**，34/34 tasks 执行，319 复制/392 仓库输入前后一致，四项包内原生库核对 PASS；最终 HAP **30,842,790B**，SHA256 `4C4292881291C769B3039E01F895BF75C6C526070DB063AB78224698743015E1`。

版本保持 **dev19/1000019**。独立 Music SDK probe **SUCCESS /23.545s**，四音乐模块实际严格检查并 emit；final 产品 entry graph 未引用这四模块，probe 不作为音乐 UI 或设备运行资格。本轮包 unsigned/uninstalled，设备验收 **NOT_RUN**；实际音频 codec/声音、在线歌词、解密、封面、原件 GC、protected 宿主与完整 Flutter/Windows parity 均 **OPEN**。交付分支仅 `codex/ArkTsUI`，不并入主线。详见 [v29 验证](reports/ui-source/v29/validation.md)。

以下 v28 及更早历史叙述原样保留；其中数字和“当前”只指各自当轮范围。该段仅记录 v29 历史资格。

2026-10-09 **v28 当前分支检查点**：多行待办的纯行格式检查或剩余额度计数失败后，可显式“重新检查”。已派发的格式请求保留原 old/new、剩余额度及固定 wire；计数失败则在同一 owner、revision 和完整 raw 边界内显式重算；失败行独立保留，另一行成功不会清除其错误。同一完整选区回声保留重试资格，实际选区变化仍撤销原重试；迟到结果不覆盖较新原始输入。

最终实际 ETS/tool **922/922 PASS，0 fail/skip/cancel**（36 suite 文件、126 项输入前后一致，30,246.7672ms）；独立四 suite **161/161 PASS**、22 项运行输入一致，属于上述全量范围，不重复累计。最终完整 API26 **SUCCESS /17.582s**，34/34 tasks 执行，315 复制/381 仓库输入前后一致，四项包内原生库核对 PASS。最终 HAP **30,281,859B**，SHA256 `FF9C81704042FF053C2BCE6214E5AD56EDAD4A3906B2D66B06D2E9E273A1A2B5`。Rust/C++ 源码未变，双 ABI `.a` 复用冻结 v27，279 项 native 来源重新核对；本轮未新增 Rust 构建或测试。

版本保持 **dev19/1000019**。v28 包 unsigned/uninstalled，设备验收 **NOT_RUN**；本轮对既有 API26/x64 上已安装 v27 的标题/正文准确可见输入仅为 **PASS_SCOPED**，业务保存与重启恢复 **NOT_RUN**，见 [限定设备记录](reports/ui-source/v28/device/validation.md)。音乐仅完成只读源码复用审计，无音乐产品源。完整 Flutter/Windows 对齐仍 **OPEN**，仅交付 `codex/ArkTsUI`，不并入主线。详见 [v28 验证](reports/ui-source/v28/validation.md)。

以下 v27 及更早内容完整保留为历史；其中验证数字和“当前”表述仅指各自当轮范围。本轮资格以以上 v28 摘要及其验证记录为准。

2026-10-09 **v27 历史分支集成检查点**：基于 `4724f01f`，普通卡片新增从真实当前完整 format2 和迁移 Origin 验证得出的 `content_kind`。实际 Index 重新编辑先读最新全文 source，以 `current_v2` 保存正文并保留 TaskId、完成状态、顺序、退役身份、分类/阶段、收藏及未知字段；合法 `v2` / `legacy` 来源均使用该正文模式，旧 own LF 不授予新基线。当前完整子草稿重启恢复已接原严格 Session、固定计划、实际 S2 父历史及当前 S3 writer，读取不提交业务，退役/关闭仍显式核对，原 wire 和 Unknown 独立保留。

完整实际 ETS/tool **903/903 PASS**（36 suite 文件、125 项实际输入前后一致），SDK 窄修后 Recovery 子集 **143/143 PASS**，Native **191 library +3 binary PASS**（17 条默认条件 ignored）。新双 ABI release **PASS 并采用**，279 项 native 来源，ARM64 **57,055,756B /5329F277…**、x64 **55,469,756B /EB390E7F…**。fresh retry1 完整 API26 **SUCCESS /28.199s**，34/34 tasks 执行，315 复制/378 仓库输入前后一致，四项包内原生库核对 PASS；最终 HAP **30,267,399B /059504B9…**。版本仍 **dev19/1000019**，包 unsigned/uninstalled，新设备验收 **NOT_RUN**，完整 Flutter/Windows 对齐 **OPEN**；仅交付 `codex/ArkTsUI`，不并入主线。首轮 SDK 失败与模型旧文案失败/drift 保留为历史，不混作最终资格。详见 [v27 验证](reports/ui-source/v27/validation.md)。

以下完整保留各轮交付时的历史记录；旧段落的“当前”仅指其当轮范围。

2026-10-09 **v26 当前分支基础检查点**：增加按真实当前全文 source/CAS 编辑 V2 正文的 `current_v2`，保留实际 TaskId、完成状态、顺序、分类/阶段、收藏和未知字段；增加固定父草稿/退役历史只读读取与模型当前子 writer 恢复。原固定请求和 Unknown 不变。真实 Store DTO 检查补修可选空游标省略时的回执解析，以及退役历史确认后仍停留在 Unknown 的状态。

完整实际 ETS/tool **869/869 PASS**，Rust **187 library +3 binary PASS**（16 条默认条件 ignored；新两份 DTO 导出与7个实际崩溃边界单独通过）；双 ABI release 和最终完整 API26 **SUCCESS /27.403s**，未签名包 **30,198,963B /90C3171D…**。版本仍 **dev19/1000019**；只推送 `codex/ArkTsUI`，不并入主线。**本次新增 current-child 重启恢复/current_v2 重开尚未接入 Index，设备验收 NOT_RUN，完整 Flutter/Windows 对齐 OPEN**。详见 [v26 验证](reports/ui-source/v26/validation.md)。以下保留各轮历史范围。

2026-10-09 **v25 历史分支检查点**：主页面保存已接入持久原请求的 prepare/issue/save/inspect 和只读发现/恢复入口；已确认业务后，准确 S1 关闭原草稿，完整较新 S2/S3 通过 typed business source0 子草稿接续，再条件退役父草稿。Unknown 保留固定原 wire，首次 prepare 明确未写入时只释放该提案，完整输入保留。重启后已计划步骤只读恢复 native 固定 literal，需显式核对，不生成另一套操作。

本轮完整实际 ETS/tool **857/857 PASS**，Rust **177 library +3 binary PASS**（13 条默认条件 ignored，文档检查单独顺序通过），新 **48 个实际 Store 崩溃边界 PASS**；fresh 双 ABI 和 API26 完整产品构建 **SUCCESS /15.363s**，未签名包 **30,173,833B /9590D87D…**。详细结果见 [v25 验证](reports/ui-source/v25/validation.md)。**新 native / 新页面流程设备验收 NOT_RUN**；父草稿已缺失或子草稿已推进后的页面重启接续、关闭后卡片重开并继续全文 owned todos、元数据/TaskId 编辑后的完整对齐仍 OPEN。未将局部检查计作完整 Flutter/Windows 功能等价。版本保持 **dev19/1000019**，只推送 `codex/ArkTsUI`，不并入主线。以下记录保留各轮历史范围。

2026-10-07 **v24 历史分支检查点**：普通字段恢复选区先核焦点与 lease owner；待办初建控件用一次性初始化能力确认原始显示回声，避免其被误报为未完整捕获。冻结 Index `AFF77EB7…` / Todo `83B6C6A5…`。API26/x64 的独立 UI 候选 **29,107,139 字节 / B62DBD23…** 恢复公开 D 草稿，准确读回 `first 汉字 🧪 é.` 并显示 **13/1000**；随后“保留草稿”成功关闭编辑器、草稿数仍为3，业务提交数为0，两个阶段限定 **PASS**。该候选复用旧 v22 native，不包含新 intent 后端；见 [实际阶段证据](reports/ui-source/v24/device-fixed/progress-clipboard.json)与 [安装身份](reports/ui-source/v24/device-fixed/installation.json)。此前 96C0、3116 和诊断候选的失败或未知结果保留，不以本次限定通过覆盖。

本轮另冻结独立业务 intent journal 与 `EditorBusinessSession` 基础：prepare 保留完整原 Submission/publication 和 pins，issue CAS 持久生成实际 save/inspect literal，分 part 原样读回后才显式保存；Unknown 只核对或重试固定原 wire，prepared 可条件取消、issued 不可取消。首请求签发后晚 S2/owner 失效可显式只读恢复后结算原 S1，不消费 S2。原生库 **165 PASS /11 default ignored**、附件二进制 **3 PASS**，新24个真实 Store crash 向量及完整 DTO 导出已分别执行；ETS Session **30/30 PASS**，含真实 Store issued/closed 全五 part DTO，独立 API26 public-API 编译 **PASS /9.480s**。见 [native审计](reports/ui-source/v24/editor-intent-native-audit.md)、[Session审计](reports/ui-source/v24/editor-business-session-audit.md)和 [隔离SDK](reports/ui-source/v24/session-sdk/sdk-audit.md)。阶段/元数据回执不证明业务提交，development proof 不是 protected handoff 资格。

**本轮完整实际 ETS 模型807/807 PASS、0 skipped（11837.3834ms）；271项native来源构建前后一致，新ARM64/x64 release采用分别为56,517,238字节/E416EA7F…及54,925,386字节/A99CF367…。完整API26产品构建SUCCESS /13.893s，34任务fresh、313项完整复制、364项仓库输入构建前后字节一致，4项包内.so核对PASS；最终未签名HAP为29,381,667字节/F6EEEAE2D2175A7EA54DCEF582EA1BD5D15E324D48E65583B752775B4EC8925C，未安装。** 首轮隔离副本漏hvigor配置、13ms/0任务失败的日志和清单保留；仅补完整验证副本后在新retry1构建成功，生产源码未改。见 [v24统一验证](reports/ui-source/v24/validation.md)。 新 Session 尚未接 Index 保存/恢复入口；业务 source0 子草稿交接、`saved_exact` 关闭、详情变更后重新编辑、新 native 设备运行及完整输入/保存/重启闭环仍 **OPEN**。SDK 或旧 native UI 候选不能代替这些资格。版本保持 **dev19/1000019**，只推送 `codex/ArkTsUI`、不并入主线；完整 Flutter/Windows 对齐仍 **OPEN**。以下 v23/v22 及更早段落保留各轮历史事实。

2026-10-07 **v23 历史分支检查点**：待办组件补上完整状态快照门禁和恢复选区回调分类，755 项模型检查与 API26 构建通过。最终未签名包 **29,102,519 字节 /935E1B2E…**，337 项仓库输入及四项包内 native 核对通过；复用未变的 v22 Rust 双 ABI，最终包尚未安装。首个 `3116FBB8…` 候选设备恢复仍 **FAILED_OR_UNKNOWN**，关闭未执行。新业务接续文件仅为候选设计，未接入生产；完整对齐仍 **OPEN**。见 [v23 验证记录](reports/ui-source/v23/validation.md)。以下 v22 与更早段落保留历史交付时的事实。

Rust + ArkUI 的鸿蒙迁移工程，独立保存在本目录。当前源码版本为 **0.1.0-hmos-dev.19 开发预览**；尚未与 Flutter 功能等价，不能替代正式资料库。各版本的构建、模型与实际设备证据分别记录。

2026-10-07 v22 历史同步为 **恢复输入门禁修复与严格业务保存基础检查点**。Index 的恢复标志与视图挂载归属改为响应式状态，owner 未挂载时不构建输入控件，解除恢复后的待办 Add 禁用。`editor_save` / `editor_commit_inspect`、单次事务的 `continued_todos` 和独立 ETS 协调器已实现并完成有界验证，**尚未接入 Index，也没有业务成功后的 source0 子草稿交接**。版本仍 dev19；完整模型 **742/742 PASS**、fresh双ABI及最终API26产品构建 **SUCCESS /9.653s**，HAP **29,101,587字节 /41688FDA…**，334输入与四项包内native核对通过；新最终包未安装，见 [本轮验证](reports/ui-source/v22/validation.md)。

现 Index 的 raw fork 继续保留原 source 和业务 CAS 冲突；新基础可核准确原 wire、publication 与历史结果，却不自动重基或恢复产品在途业务请求。完整 Rust **158 PASS /9 default ignored**、新专项14 PASS、实际 Store14故障边界、实际 Dart50全量 normalization 对照、ETS23项与隔离 API26 编译通过，分别见 [native审计](reports/ui-source/v22/editor-business-native-audit.md)和 [协调器审计](reports/ui-source/v22/editor-business-model-audit.md)。SDK 生命周期撤销仅是应用接纳边界，不证明系统输入队列已排空。完整 Flutter/Windows 目标仍 **OPEN**；[v21界面检查点](reports/ui-source/v21/validation.md)及更早报告保留各轮当时事实。

API26/x64 设备已安装独立 UI 候选 **28,799,011字节 /96C0AB68…**，它只含 f9 界面加上述两项状态修复，复用旧 b486 native，**不含本轮新业务后端**。公开 D 恢复与Add空行限定 PASS；首次文字输入仍为 **FAILED_OR_UNKNOWN**（准确捕获字段undefined，Back退出）。之后独立恢复阶段 **PASS**，实际读回`first 汉字 🧪 é.`，原失败没有覆盖；再点保留仍 **FAILED_OR_UNKNOWN**，因“当前事件尚未完整捕获…草稿清理已停止”保持编辑器打开、草稿保留，完整关闭/业务保存闭环未通过。新最终产品包设备资格不得套用这个候选。旧150003崩溃及 [v21记录](reports/ui-source/v21/validation.md)保留原事实。

此前发布的 **dev20 源码检查点** 新增 Flutter 输入格式处理、多行待办模型/组件和新卡待办原子保存，完整模型617项、Rust123项及实际Flutter/Dart对照通过。**当时 Index 尚未接入新UI，版本号仍dev19。** 该检查点包未安装；已发布dev19包的安装、旧草稿和TSV附件恢复另有设备记录。见 [原检查点范围](reports/ui-source/v20/checkpoint-status.md)与 [原验证记录](reports/ui-source/v20/validation.md)；以下dev19及更早段落保留其交付时事实。

2026-09-27 跟进：按 Flutter `versioned_task_panel.dart` 接入待办重命名、上下移动、批量完成与移除确认。共享 Rust TaskId 模块与当日参照一致；通过主机测试、双架构构建和 x64 模拟器验证。见 [dev.4 验证记录](reports/ui-source/v4/validation.md)。

已提供实际 HAP、Rust OHOS 双架构构建、ArkTS 界面、ArkUI NDK 原生外观预览、N-API 异步桥与共享核心事务。已在 Pura X View / HarmonyOS API 26 x86_64 模拟器安装、启动、建卡保存；另有设备侧 Rust 自检。

2026-09-27 dev.5：接入七种面板风格、独立深度及完整材质跟随关系；修复公共边缘层百分比尺寸造成的错位/贯穿框线。最终安装包的设备截图与此前诊断图分开保存，见 [dev.5 验证记录](reports/ui-source/v5/validation.md)。持续追平目标见 [对齐计划](docs/ALIGNMENT_PLAN.md)。

2026-09-27 dev.6：修复短内容被滚动容器居中造成的大块留白，按 Flutter 固定 14 vp 列间距排列卡片；增加侧栏收起/展开、五页滚动位置保留和设置返回恢复，并支持遵循系统旋转锁定的自适应方向。880 vp 竖屏与 1488 vp 横屏的实际设备证据见 [dev.6 布局验证](reports/ui-source/v6/validation.md)。

## UI 源码对齐

2026-10-07 dev.19：字段按真实 Flutter `characters 1.4.1 / Unicode 16.0.0` 的 grapheme 规则计数，标题/传入待办字段/假设/结论/正文上限分别为 **60/1000/5000/10000/20000**。当前UI的待办字段仅为待添加单条输入，未复现Flutter全部已有行与待添加行的聚合1000和行间选区模型。粘贴先异步检查选区替换后的完整未来文字，再导入原件；确认 pin 后用实际资产引用重检，失败保留已确认附件。移除编辑控件的 UTF-16 `maxLength`，显示异步计数，超限完整输入保留；raw journal/IME 沿用既有结构与字节预算，业务保存和粘贴拒绝活跃 composing 或超限。待办重命名成功回执仅在原 owner、epoch 和完整输入一致且无 composition 时关闭编辑器，迟到候选继续保留。真实 Flutter 的 **1,198 组完整对照 PASS**，完整实际 ETS 模型 **535/535 PASS**，Rust **106 PASS**，三项默认条件 ignored 已单独 fresh 比较通过。最终 **0.1.0-hmos-dev.19 /1000019** 的 API26 未签名 debug HAP **SUCCESS /11.302s**，**28,164,478 字节**，SHA-256 `F7A913980CF3213536820727A677EEC04EA169FE2B65CE16E305F352D14BE4EC`；见 [dev.19 验证记录](reports/ui-source/v19/validation.md)。**dev.19/dev.18 均未安装，当前设备仍 dev.17，新包设备验收 NOT_RUN**。完整 Windows/Flutter 对齐目标仍 **OPEN**。

dev.19 已改正旧 dev.18 字段按 UTF-16 计数的误限，并将待添加单条待办输入从500提高到1000；Flutter多行待办聚合和行间选区模型仍未齐。富转换输出也按 Unicode16 grapheme 检查。完整 worker/转换输出/序列化及共享业务字节预算仍独立生效，不保证 20,000 grapheme 一定可保存。直接输入保留超限，与实际 Flutter 默认 formatter 的自动截短行为存在明确差异；系统 IME、选区 affinity 和全篇连续选择仍未齐。独立 API26 双指测试工具已构建 main/test HAP，10 项工具模型通过，但未安装、未注入实际设备手势；不能计作图片手势验收，见 [字段审计](reports/ui-source/v19/editor-field-policy-source-audit.md)与 [双指测试工具审计](reports/ui-source/v19/image-multipointer-tester-audit.md)。

2026-10-07 dev.18 历史交付：剪贴板来源按真实 Flutter UTF-16 单元限制分档，修复中文/emoji 被旧 2 MiB 字节上限误拒，以及系统 Unicode RTF string 无编码标记导致的 ANSI 误读；图片基础手势修复焦点、边界、识别器接管和旧事件身份。最终 **0.1.0-hmos-dev.18 / 1000018**，完整实际 ETS 模型 **464/464 PASS**，Rust 主机 **98 PASS**，两项条件实际 Flutter 对照单独通过，ARM64/x64 原生重新构建。API 26 未签名 debug HAP **SUCCESS / 6.782 s**，**27,866,016 字节**，SHA-256 `910F3069B7979E5F8C6CF9E7DC770DF6E342725D493798DDE38F317524DB7DE2`。本轮为源码、模型与构建分支交付；**dev.18 未安装，设备验收 NOT_RUN**，设备仍为 dev.17。见 [dev.18 验证记录](reports/ui-source/v18/validation.md)。完整 Windows/Flutter 对齐目标仍 **OPEN**。

dev.18 来源上限为 plain/HTML/XML **2 Mi UTF-16 单元**、RTF **8 Mi**，分别使用 **6,291,459 / 25,165,827 bytes** 包络；RTF 8 Mi 只对齐 Flutter 可达的 **无插件本地分支**，正式 RustStudioPlugin 仍统一 2 Mi 单元且插件请求 64 KiB，无异常 fallback。系统 Unicode RTF string 保存为确定性 **UTF-8+BOM serialization**，不声称原始 document bytes；ArrayBuffer 原件逐字节保留。孤立 surrogate 在编码前拒绝，合法 emoji/有意 U+FFFD 在读取层保留；native RTF 输出仍保守拒绝 U+FFFD，严格损坏编码/NUL/不支持 RTF 与 Flutter 宽松解码有差异。64 MiB/20 槽/sidecar 与草稿 pin 预算未放宽；该轮字段 grapheme 误限和待添加单条500限制已由dev.19改进；Flutter多行待办总量模型仍未齐，Flutter 200 MiB 附件容量仍未对齐。

dev.18 图片基础手势模型 **30/30 PASS**：移动双指焦点同步缩放/平移，单指与纯双指 pan、pinch 接管、边界立即反向及 end/cancel/旧令牌/时间戳围栏。按实际 Flutter tight InteractiveViewer 的布局边界限制有效手势缩放 1–2.5；既有按钮和双击复位是 HMOS 补充。最终包图片手势 **NOT_RUN**，惯性/fling/scale-velocity 动画尚未实现，GIF/损坏格式未验，见 [图片手势审计](reports/ui-source/v18/image-gesture-source-audit.md)。

dev.17 的独立后续设备观察限定确认：自有控件系统复制的普通文字粘贴、TSV 转 Markdown 与 UI 已确认原件 pin；系统导出选择器已打开，但目的地和导出字节核验未完成。跨进程恢复、业务保存及 HTML/RTF/Office 等实际提供者仍未验收，详见 [后续记录](reports/ui-source/v17/follow-up-validation.md)。这不计为 dev.18 设备通过。

2026-10-07 dev.17 历史交付：接入授权 PasteButton 的系统剪贴板快照，按实际提供的 plain/HTML/RTF/Spreadsheet XML、原始二进制图片/文件和 PixelMap 准备原件，复用 durable import/pin；HTML 内嵌图片仅在确认 pin 后替换为持久资产引用。一次性来源绑定剪贴板 changeCount 和编辑目标，URI 不进入文件选择器授权表、不持久保存或跨读取复用；先完整检查正文、槽位和预算，再逐项确认，未知导入保留原请求。原件、转换、图片提取和冻结选区插入已有源码与模型覆盖；**真实系统富内容粘贴、Office 提供者及保存/重启/导出闭环 NOT_RUN**。最终版本 **0.1.0-hmos-dev.17 / 1000017**，完整实际 ETS 模型 **402/402 PASS**，API 26 未签名 debug HAP 构建 **PASS / 9.467 s**；包 **27,815,034 字节**，SHA-256 `D9DECC46BB0E953BB56A4CDC5DBBB71D0B863E6380C273CC677B73C36689C03F`。301 项构建输入 disk 与 staged 核对均 PASS，见 [dev.17 验证记录](reports/ui-source/v17/validation.md)。完整 Windows/Flutter 对齐仍 **OPEN**。

dev.17 交付时的容量差距（来源字节限制已由 dev.18 改进）：原生转换上限为 2 MiB 原件字节，Flutter 来源上限按 2 Mi UTF-16 单元计；较大富格式原件可在附件预算内保留，但转换失败须明确提示。系统快照最多 20 条记录，展开图片/原件仍共用剩余 20 个 spool 槽和含 sidecar 的 64 MiB 预算，不能据此宣称 Flutter 200 MiB 附件容量等价。该轮字段UTF-16计数和待添加单条500限制已由dev.19改进，Flutter多行待办聚合/行间选区仍未齐；直接输入控件、IME、全篇连续选择、生产捕获证据链及 HUKS 保护仍未补齐。

2026-10-07 dev.16 历史交付：实际运行 dev.15 后复现媒体中心单击仍不能显示控件，关闭入口可以响应；负面截图另存于 [dev.15 后续设备观察](reports/ui-source/v15/device-current)，原公开验证报告保留交付时的事实。dev.16 修复隐藏控件子树继续参与命中，并按预览令牌重建手势和控件节点。最终实际 ETS 模型 **303/303**、API 26 HAP 构建通过，未签名包为 **24,857,891 字节**，SHA-256 `A971227AC2D39730C2228972B513DBAAB4049E1C9E9AAB49397517BFB0208C7C`。已在既有 x64 模拟器安装并读回版本 `1000016`，恢复同一 `HMOS-media-20261007-A` 草稿的 WAV/MP4 两个 pin；原生 WAV 两次观察均为 **0:00 / 0:12、无自动播放**，中心单击后控件实际可见的截图已复核。播放时间从 0:01 推进至 0:03，暂停后两次均为 0:06，限定播放/暂停检查通过；真实音频输出未证明。首次全屏实际进入横屏，但驱动裁剪断言停止，阶段为 **FAILED_OR_UNKNOWN**，随后只读核对横屏状态通过；首个Back驱动在动作前断言停止，修正驱动后fresh Back恢复1320×2232竖屏、正常系统栏和同一0:06暂停预览，关闭后回编辑器保留原两份附件ID/名称，截图已实际复核。本次按用户要求收束为媒体点击修复分支更新，多选/空标题新设备流程、seek/全屏手势、视频与系统文件预览仍未验收，详见 [dev.16 验证记录](reports/ui-source/v16/validation.md)。完整对齐目标仍开放。

dev.16 后续媒体观察单独记录：同一已安装 `A97122…` 包的 MP4 0:00/0:12 准备且无自动播放、播放时间推进、暂停稳定、横屏全屏、左右双击 ±10 秒/水平拖动、普通进度拖动和 Back 返回竖屏已有真实限定 PASS。初次 Back 驱动错误仍保留；Home 尝试后仍在应用内，后台生命周期为 **NOT_QUALIFIED**。这些结果不证明 dev.17 设备运行，也不证明真实音频输出、完整格式矩阵或系统文件预览，见 [后续限定验证](reports/ui-source/v16/follow-up-validation.md)。

dev.16 最终构建输入 **298 项**已分别从工作文件和暂存索引核对通过，并匹配 `A97122…` 包；见 [工作文件核对](reports/ui-source/v16/build-manifest-disk.log)与 [暂存索引核对](reports/ui-source/v16/build-manifest-staged.log)。字节核对不代表推送、签名或未跑的设备资格。

2026-10-07 dev.15：按 Flutter `importFiles` 接入系统选择器多选，单批最多 20 个并受当前草稿已选附件和全部暂存导入记录的剩余额度限制；按返回顺序逐项准备、独立操作身份导入和确认 pin，不只处理首项。确认导入后，仅当当前标题仍为空白时，以文件名前 60 个 UTF-16 单元补齐标题，和新增 pin 同次保存；新标题不被迟到结果覆盖。取消、失败、未知结果、编辑器或世代变化停止后续项，已确认项和原请求保留。清理 spool 后再次核对原编辑器，加入附件绑定卡片/草稿身份；切换编辑器清空旧批次进度。

媒体预览补齐控件显隐、交互后 3 秒隐藏、拖动时保留控件和 300 ms 过渡；全屏增加水平拖动定位、左右双击 ±10 秒及连续点击累计反馈，迟到手势/计时器/旧 surface 不借用新预览身份。最终实际 ETS 模型 **303/303**、API 26 HAP 构建通过，未签名包为 **24,856,916 字节**，SHA-256 `7347C8A8E2136D33A888BDD606766D788A6729633D7449A4BBA16F9CF8624A4B`。本轮交付范围为源码、模型和构建；**dev.15 实际设备验收 NOT_RUN**。本轮另在已安装的 dev.14 / `43E402…` 包上完成 WAV 12 秒准备、无自动播放、播放/暂停、进度、全屏/返回和关闭基线；视频仅导入成功，播放与 PDF 尚未跑，不能算 dev.15 新控件或多选验收。详见 [dev.15 验证记录](reports/ui-source/v15/validation.md)与 [多选源码审计](reports/ui-source/v15/import-source-audit.md)。当前 Flutter 参照未传纵向音量/亮度回调，相关手势默认禁用，不作为已默认启用的附件目标；真实音频输出、媒体格式矩阵和完整控制设计的设备资格仍开放。

2026-10-07 dev.14：按 Flutter 附件预览源码接入音频/视频播放、暂停、进度拖动和当前/总时长，打开后不自动播放。视频通过原生 XComponent 显示，完整核验的私有文件以只读 FD 和准确长度交给 AVPlayer；关闭须先等播放器释放和 FD 关闭，再清理文件，失败保留原会话供显式重试。前后台变化暂停播放，不自动恢复。全屏接入 WindowKit 的方向、布局与系统栏控制，退出时恢复原窗口快照；恢复失败保留退出入口。该轮未复现全屏水平/双击定位和完整控制过渡，随后由 dev.15 补接源码。dev.15 重新核对确认纵向音量/亮度需回调且本参照未传，不应将其描述为当前参照已默认启用的目标；dev.14 原验证报告保留当轮记录。

普通文件的“打开”接入 PreviewKit 系统预览，沿用 Flutter 可执行/脚本类型的导出限制。预览文件保留安全名称与扩展名，仍按当前业务修订或已确认草稿 pin 完整核验；系统窗口关闭或返回应用不等于其他阅读者已经结束，不自动删除。用户通过“已结束查看，清理临时文件”入口结束本次查看，状态未知时保留原文件且不重放打开请求。这是系统预览路径，不是任意格式默认应用打开的等价证明。dev.14 实际 ArkTS 模型 **226 项**及 API 26 HAP 构建通过；Rust/原生实现本轮未变，旧 72 项 Rust 结果不计为本轮新跑。最终未签名包已安装到既有 x64 模拟器，并恢复本轮公开文字草稿；音频选择在浏览 Download 后返回应用，未观察到精确测试文件且未选中任何文件，驱动断言终止。复查同一草稿仍保留原文、零附件且未发布业务卡；这不能证明确定的选择器缺陷。原生解码、进度/全屏、音频输出与 PreviewKit 可读内容全部 **NOT_RUN**。包身份和原始观察见 [dev.14 验证记录](reports/ui-source/v14/validation.md)，旧 dev.13 截图不计为新功能验收。

2026-10-07 dev.13：按 Flutter `idea_markdown.dart` 的 URI 规则解析 `attachment:` 图片/GIF，以名称或资产 ID 匹配当前选中附件；段落与表格的同资产引用共用一次完整字节核验。图片使用 SDK 文件 URI，来源、pin 或世代改变时释放旧预览，迟到回复不会恢复已移除图片。独立预览加入读取/解码状态、0.8–2.5 倍缩放、受限平移和复位；编辑器附件行可直接导出已确认 pin，无需先保存业务卡。清理失败保留原令牌与预算，并提供显式重试入口。

dev.13 最终检查：Rust 主机 **72 项**、实际 ArkTS 模型 **163 项**通过，API 26 HAP 构建成功。最终包在既有 x64 Pura X View2 实际显示中文名称引用的内嵌图片，点击预览、按钮放大至 125% 和复位至 100% 通过；编辑器原始 pin 通过系统选择器导出，1,924,867 字节与原件逐字节一致。同一测试卡保存后，实际表格单元格图片、缺失引用/远程读取提示和重启无新增草稿通过；查询观察中断后按现有卡身份核对，没有重复保存。移除该选中图片后，保存前旧图立即变为缺失提示；显式保存并重启保持同一卡身份、原始 Markdown 不变、零附件且无剩余 raw journal。完整设备范围见 [dev.13 验证记录](reports/ui-source/v13/validation.md)。本轮复用 dev.12 的双架构原生库字节，未新增 ARM64 构建或真机证据；实际损坏图片解码、双指/平移手势及 GIF 动画尚未验收。当前仍为未签名 debug HAP。

dev.12 历史检查：Rust 72 项、实际 ArkTS 模型 119 项通过；双架构构建与 x64 原生附件/FD 检查通过。实际选择器导入中文文档、图片草稿恢复/预览、同卡保存、两份导出逐字节一致、取消无新增 journal、只移除一个引用后重启读回通过。最终类型图标和扩展名来自 Flutter 源码；这是 dev.12 包的限定证据，详见该轮验证记录。

2026-10-05 dev.12：接入系统文件选择器的实际 URI 内容流，复用原 durable import 状态机和草稿附件 pin，支持新卡与已有卡导入、保留、重启恢复、移除当前引用和按修订核验后导出。图片/GIF 可从已核验的私有临时文件预览；原 URI 或导入 spool 消失后，已确认 pin 仍可读取。附件身份、别名、元数据和完整字节校验参与草稿与业务保存，已提交的原业务操作可在草稿推进或弃稿后精确核对。Windows 主机草稿 24 项、实际 ArkTS 草稿模型 25 项、实际 Engine 附件集成 3 项通过，独立主机 runner 为 PASS_SCOPED；这不是 OHOS FD、系统选择器或该轮设备验收。完整证据与设备结果由 [dev.12 验证记录](reports/ui-source/v12/validation.md)分别记录，主机范围见 [附件主机验证](reports/ui-source/v12/attachment-host-review.md)。该版尚缺的 Markdown 内嵌附件图片和编辑器附件行导出已由 dev.13 接入；音视频播放、通用文件外部打开和多文件选择仍待补齐。

2026-10-05 dev.11：按 Flutter 的阅读流程，点击卡片先打开 Markdown 详情，再显式进入现有草稿编辑器。详情提供分类、阶段、独立 TaskId 勾选、收藏、复制和删除确认；卡片正文长按与菜单提供查看、编辑、复制、转项目、组件设置和前后移动。五个页面各自持久保存自定义顺序，筛选移动保持隐藏卡片的位置；独立拖动柄通过当前来源、页面/查询条件、视图修订和一次性令牌检查。完整拖动边缘自动滚动、鼠标/键盘上下文手势和详情内完整任务编辑仍需补齐。见 [dev.11 验证记录](reports/ui-source/v11/validation.md)。

2026-10-05 dev.10：正文预览改用 Rust CommonMark 解析投影，原生显示行内强调、删除线、嵌套列表、引用、完整代码块和横向表格，链接由用户点击打开，远程图片点击后读取。原始 HTML 只显示为文字。粘贴入口接入鸿蒙授权 PasteButton，按字段和 UTF-16 选区插入完整文字，正文 TSV 复用原 Rust capture 转为 Markdown 表格；超限与异步目标变化拒绝插入，原文字保留。当轮尚未接完整富文本、Office 和剪贴板图片/文件；dev.17 后来接入本地富内容路径，设备提供者资格单独记录。文件选择器附件另由 dev.12 接通。见 [dev.10 验证记录](reports/ui-source/v10/validation.md)。

2026-10-05 dev.9：按原 `editor_draft` schema/model 接通文字草稿私有事务日志，保留完整来源、世代 CAS 和原操作历史回执。新卡草稿不创建业务卡；关闭时确认最新文字再保留，提供草稿列表、恢复和确认弃稿入口。仅查看未编辑的已有卡片不占用草稿槽。正文宽度达到 Flutter 的 590 vp 条件时编辑/预览并排，实验字段改为多行。真实验证和限制见 [dev.9 验证记录](reports/ui-source/v9/validation.md)。原始候选串可保留为文字，但普通控件不能重建原 IME 会话。

2026-10-05 dev.8：接入原 Rust 查询计划和 `query_v2`，覆盖标题、正文、假设、结论与附件元数据名称搜索，分批筛选、UTF-16 标题排序与稳定收藏排序；ArkTS 查询去抖并丢弃过期结果，切换条件立即清除旧结果，同页保存保留最近确认的成员并刷新修订。仍限定 256 张开发库；默认顺序是源协议的反向 ID 顺序，不是创建时间。实际验证与设备环境边界见 [dev.8 验证记录](reports/ui-source/v8/validation.md)。该轮仅验证附件查询元数据，附件导入的实现和证据另见 dev.12。

2026-09-27 dev.7：卡片区改为单滚动视口中的原生懒加载瀑布流，按页面/卡片身份维护视图，按修订刷新内容；排序、过滤及卡片高度变化同步使位置缓存失效，避免错位或重叠。16 张长短交错记录通过设备上的收藏、正文增减、排序、空结果及完整遍历检查。见 [dev.7 验证记录](reports/ui-source/v7/validation.md)。这不解除现有 Rust 查询的 256 张限制，也不是内存峰值或真机验收。

已按活跃 Flutter 的 main.dart / appearance.dart 补齐紫灰玻璃工作台、专用分类卡片、外观与材质子页、色盘、字体、日常清单、音乐空状态和独立编辑弹窗，并实际渲染源码参照图与鸿蒙截图比对。详见 [源码对应和验证](docs/UI_DESIGN_DEV3.md)，可查看 [并排截图](reports/ui-source/compare.html)。这不是完整 UI 等价声明。

## 使用与构建

使用 DevEco Studio 打开本目录。默认包名 `dev.morrow.hmos`，不覆盖 Flutter 应用。启动后打开独立的本地试验工作区。卡片保存于应用沙箱的 `hmos-development.sqlite`，不读取现有桌面资料。

```powershell
# 在本目录执行；首次 ohpm 依赖安装可用 devecocli build 或 Studio 同步。
./scripts/build-rust.ps1 -Test
./scripts/build-rust.ps1 -Abi arm64-v8a
./scripts/build-rust.ps1 -Abi x86_64 -Runner
./scripts/build-hap.ps1
./scripts/check-reference.ps1
```

环境：Rust 标准库 `aarch64-unknown-linux-ohos`、`x86_64-unknown-linux-ohos`；API 26 SDK；Cap'n Proto 1.4.0。脚本提供本机已验证路径，`build-rust.ps1 -Sdk` 与 `build-hap.ps1 -Studio` 可覆盖 SDK/Studio 位置。Cap'n Proto 可执行文件须在 PATH，脚本也加入本机已部署目录。

HAP 输出：`entry/build/default/outputs/default/entry-default-unsigned.hap`。当前模拟器接受该调试安装；**不是已签名发布包，也不是 ARM64 真机验收**。构建脚本关闭本工程 hvigor daemon，避开当前全局 daemon 锁问题，不删除全局缓存或停止其他构建。

## 已接通范围

- 卡片标题、正文、假设、结论，新建和修改；类别、阶段、收藏、搜索和删除视图。
- 字段与待添加单条待办输入按 Unicode16 grapheme 异步计数，粘贴/业务保存检查完整未来值；原始输入、UTF-16 选区与 IME 草稿分别保留，超限不静默截短。完整字节预算和保存失败仍独立检查。
- V2 TaskId 待办新增、独立勾选、重命名、上下移动、确认移除；同名任务不会联动。批量勾选经确认后与当前阶段在同一事务提交，普通排序/重命名保持阶段和完成状态。
- 直接调用现有 `cards_v2` / `tasks_v2`，通过 `morrow-core::HostRuntime` 的对象授权、版本化 CAS 与原操作幂等事务保存。
- 开发库查询从单次 WAL 快照读取完整属性，复用 `query_plan_v2` 的 128 项 / 64 KiB 帧预算、分页过滤和排序归并；回收站保持独立撤销视图。此本地调用没有生产 guest 执行、查询捕获或审计权限证据。
- 删除后仅允许 **8 秒内撤销**，沿用共享核心的规则，不提供永久恢复承诺。
- `u64` 修订和时间戳跨 ArkTS 边界使用十进制字符串；完整源记录随修改请求绑定，不用界面投影覆盖正式内容。
- 数据库操作在 N-API worker 执行；ArkTS 串行提交。回复未确认保留同一序列化请求；正式提交后回读错误仍保留核对状态。编辑输入不会被迟到的保存回复覆盖。
- 文件选择器按当前剩余额度多选、单批最多 20 个，逐项顺序导入；取消未编辑已有卡片的选择不创建草稿 owner。确认成功后只填当前仍为空白的标题；原 import 请求持久保留并显式核对，停止后续项不抛弃已确认项。主草稿选择来源资产、持久导入或同草稿前代 pin。保存核验完整 source CAS 和 pin 字节，私有 journal/import 不计入普通卡片查询；移除引用保持其他字段与 TaskId，历史 blob 不承诺即时回收。
- 已保存附件按完整源记录及修订导出，编辑器草稿附件按准确世代导出；图片/GIF/音视频预览先核验字节。音视频预览提供播放/暂停、进度和全屏控制；普通文件走系统预览并保留显式结束查看的清理入口。Markdown 按当前附件名称/ID 解析内嵌图片，未知引用显示缺失提示，远程图片保留显式读取入口。文件流经有界原生接口，ArkTS 不接收完整附件字节数组。

## 尚未完成的关键边界

鸿蒙使用独立的应用私有内容库。从 v126 起，新库持有独占写入租约，使用 HUKS 保护签名密钥，并沿用原核心的审计封存与验签。旧库可在设置中确认启用。v127 可保存和恢复受保护库的快照，恢复依赖原 HUKS 密钥。快照包含数据库内的内容，请保存在信任的位置。[v126 验证](reports/ui-source/v126/validation.md) · [v127 验证](reports/ui-source/v127/validation.md)

新版工作台按最多 10,000 张卡片读取和排序。开发库写入受核心默认事件预算约束（1,024 条 / 64 MiB），预算用尽时停止写入。系统自动备份关闭，避免普通文件备份冒充 SQLite 一致性快照。

dev.9 的原始文字草稿在 dev.12 加入选中附件与 pin，最多 16 份活动草稿、256 个累计身份与包含 pin 字节的 64 MiB 活动预算，沿用事件队列上限。原 schema/model 字节保持固定，适配层允许来源 0、持久导入 2、同草稿前代 pin 3；来源 1/4、前驱捕获证据和父子交接仍明确拒绝。附件准备缓存也有 64 MiB 总预算，与 Flutter 普通附件的 200 MiB 上限不等价。普通控件重启后以普通文字恢复候选串，不能重建 IME 组合会话；方向/affinity 也不能从 Harmony 的起止选区事件反推。较新草稿遇到已变化的业务来源会保留并显示冲突，不隐式覆盖或重基。

dev.13 内嵌预览另限同一进程/缓存根下最多 8 个活动图片、64 MiB 活动文件；已登记预览的清理失败仍计入预算，用户显式重试仅处理这些已登记的失败目录。读取失败且尚未登记的临时目录仅作尽力清理，不在此重试账本内。此账本不扫描进程死亡后的全部物理缓存，也不是空间耗尽或拒权实测。

dev.14 媒体对话框与系统文件预览分别只允许同一进程/缓存根下一个活动文件，各自上限 200 MiB；新增系统预览入口不放宽附件导入/草稿的 64 MiB 预算。系统预览句柄同样只在进程内保留；系统窗口状态不能证明下游应用已经释放读取。API 26 没有系统栏显示开关的读回接口，因此全屏只接受已明确建立本应用系统栏基线的同一窗口；分屏、悬浮及 2-in-1 模式仍需单独验证。

**v27 已接原正式业务请求核对、当前完整子草稿 writer 重启恢复与普通卡片最新 source 的重新编辑。** 原严格 Session、固定 S2 父历史与真实当前 S3 完整记录保持独立，父缺失/退役不伪造 active parent，原 Unknown/wire 不更换；关闭后的普通卡片按 current_v2 重开，旧 own LF 不授新基线。未确认草稿保存/弃稿及附件清理的在途协调仍有进程内边界；新设备重启/保存闭环与 protected 资格仍 OPEN。附件原 import 请求与缓存另有持久恢复和核对入口；成功提交的卡片可重启读回。新 native 设备闭环、多选/空标题、真实音频输出/完整媒体格式矩阵、任意文件默认应用打开、完整富剪贴板/Office 提供者、插件运行/管理、网络服务、TLS、音乐工作区/歌词、字体文件导入、完整九语文案、完整宽屏矩阵和备份恢复仍待验收或补齐。外观与日常清单保存于 Preferences；草稿使用 Rust 核心事务日志，详见 [功能与复用清单](docs/PARITY.md)。

## 跟随主任务

功能参照：[检查项目并完成更名](codex://threads/01a085bd-7a94-7f93-8a1f-1ecf417f5ee3)。环境参照：[安装 Deveco CLI](codex://threads/01a0cc0a-76a5-7973-a6c8-eb7566100932)。

初始快照来自 `../build/io-safety-refactor`，HEAD `ddd9cc8eec224af51f4e58654c9b297332147d96`，版本 `0.1.9-test.54+58`，包含未提交增量。2026-10-05 核对该参照为 `925fb8ca` / test.57；较新 Windows 汇合工作树为 `77246617` / test.58。冻结快照未整体替换；当前有 50 个共享路径变化、72 个新增路径，文件 IO、通道、生产监督/恢复和 SDK 仍需独立审查。四个查询/卡片/TaskId 业务块哈希仍一致；查询调度和文字草稿模型分别固定来源。见 [上游审计](reports/ui-source/v9/upstream-audit.md)。

dev.12 再次只读核对三个本地参考 HEAD：`io-safety-refactor` 为 `925fb8ca6563dcb7de38db8fbdf6b005f9ad5420` / `0.1.9-test.57+61`，`win-cloud-20261005` 为 `772466177fe589cee53bc633e69f411c34610104` / `0.1.9-test.58+62`，`windows-sdk-reconstruction` 为 `20669f671152972470340a65eac3458dd2f61b4d` / 同应用版本。所查主界面、附件、富文本、草稿和暂存源码 Git blobs 相同，相关工作文件没有未提交修改；不同换行造成的文件 SHA256 差异不代表设计变化。功能线程仍在构建 Windows 测试组和验证示例插件，环境线程此前的 CLI 项目构建结论不提供本轮签名或运行资格。

2026-10-07 dev.13 只读跟进：`win-cloud-20261005` 推进至 `e83cdf1d3506b001d07ffceaaa9f98b688bcc150`，另外两个参考 HEAD 与上述 dev.12 观察相同。所查 17 个主界面、附件、Markdown、草稿和暂存源码 Git blobs 在三者中仍一致，相关工作文件没有未提交修改；本轮未发现这些设计来源漂移。功能线程当时仍在修复 Windows pipe/ConPTY 错误传播，尚未取得最终结果。范围与观察时间见 [dev.13 上游审计](reports/ui-source/v13/upstream-audit.md)，不据此扩大 HMOS 资格。

dev.14 再次只读检查上述三个参考 HEAD，没有变化；所查四个主界面/附件 Dart 源码在三者中仍为相同 Git blobs，相关路径没有未提交修改。额外核对实际安装的 `media_kit_video 2.0.1` 控制源码，明确本应用使用 `MaterialVideoControls`，单媒体不显示上一项/下一项。功能线程本轮快照报告 12 项 Windows 输出/等待修复测试通过，但仍在进行完整 SDK/VM 资格；这是源线程进度，不是 HMOS 验收。具体来源与观察时间见 [dev.14 上游审计](reports/ui-source/v14/upstream-audit.md)。

dev.15 只读核对三个本地参考 HEAD 和四个附件/UI Dart blobs，仍与 dev.14 相同；功能线程最新快照仍在进行 Windows 进程输出结算和会话接口工作，未提供新的完整资格结论。见 [dev.15 上游审计](reports/ui-source/v15/upstream-audit.md)。本轮多选和控制过渡复用已核对的 Flutter 源码设计，不把源线程进展计为 HMOS 验收。

dev.15 的结构化富剪贴板审计保留当时 **NEXT_PROPOSAL_ONLY** 的事实；dev.17 已按其方向接入本地授权快照、原件/转换/内嵌资源和确认 pin 后插入。完整提供者、保存/重启/预览/导出/移除设备闭环仍待验收，见 [原方案审计](reports/ui-source/v15/next-parity-audit.md)与 [dev.17 验证](reports/ui-source/v17/validation.md)。持续追平 Windows UI 与大部分实现的目标仍 **OPEN**。

`shared/reference.json` 固定 228 个共享文件的 SHA-256，包括 V2 新增源码。`check-reference.ps1` 比较真实工作树与快照并写入差异报告；不自动覆盖正在使用的源码。后续同步必须审查差异、更新功能清单、重跑 Rust/HAP/设备验证。没有创建定时任务或向原任务发送消息。

共享源码保留原 AGPL-3.0-only 许可与 `shared/LICENSE`；快照不是另起一套业务规则。ArkTS/C++/Rust 适配代码属于本目录；原 Flutter 与活跃工作树未修改。

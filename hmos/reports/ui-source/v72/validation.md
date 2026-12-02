# v72 工作台卡片布局与整卡拖动

2026-12-02 调试版为 `0.1.0-hmos-dev.62` / `1000062`。工作台长按卡片主体即可拖动。卡片内「⋯」保留触屏菜单，右键与键盘仍可打开卡片菜单。阶段以文字和下拉箭头打开，项目摘要用原设计的三种待办图标和最多三条待办预览，空项目的「打开项目，编辑下一步」进入详情。收件箱整理和转为项目使用图标与翻译标签。[Flutter 整卡拖动](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/pages/card_order.dart#L101-L111) · [Flutter 分区卡片设计](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/pages/workspace_pages.dart#L104-L375) · [ArkUI 拖拽](https://github.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-universal-events-drag-drop.md)

缩短卡片间距后，窄屏截图显示滚动区末尾的快捷记录与透明页脚叠在一起。最终包将页脚放在独立的布局区域，滚动内容在其上方裁剪。页脚继续使用现有提示、歌词及独立材质设置。[Flutter 页脚设计](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/little_tips.dart#L125-L151)

## 模拟器验证

- Pura X View2 用同一库和同一张收藏卡对照 dev.61 与 dev.62。dev.61 的拖动柄和菜单额外占用卡片下方 96 px，dev.62 的卡片行与卡面等高，菜单在卡面内。点按「⋯」并选「查看详情」打开原卡。
- 在「最近添加」下长按第一张测试卡的标题并拖到第二张之后。读回自定义顺序，强制停止再启动后两张卡仍按拖动后的顺序显示。验收后恢复「最近添加」。
- 对项目测试卡从卡面阶段菜单改为「推进中」，读回后恢复「已完成」。空项目的下一步按钮打开原卡详情。另建含四条待办的项目，卡面显示前三个 TaskId 对应的待办及「另有 1 步，打开查看」。
- 滚到收藏页的快捷记录区，可同时看见完整的输入框、发送按钮和下方页脚。读回的滚动区下沿在页脚按钮上沿之上，截图确认文字分开显示。
- TripleFold 安装同一最终包并进入宽屏项目页。两台模拟器均为 x86_64。宽屏整卡拖动、物理键鼠与 ARM64 真机待验证。

## 构建与回归

- 66 个测试文件共 1,428 项通过，测试实读的 186 个文件在执行后哈希一致。对照 Flutter 源文件核对了九种语言的 45 项卡片文案。阶段菜单回归覆盖本地化标签、原卡片修订和过期菜单操作。
- 双 ABI 未签名调试包 `dev62-card-surfaces-final.hap` 为 32,956,144 字节，SHA-256 `C3017AACDDE65CEACBE035C4998A593A8AE2B10A221DFD5311631B165B51E22D`。四个原生共享库与 dev.61 逐字节相同。构建、设备回执与截图保存在本地 `hmos/.build/v72-card-surfaces/`。

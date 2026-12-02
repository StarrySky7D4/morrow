# v63 工作台搜索、筛选与排序

2026-12-02 的调试版为 `0.1.0-hmos-dev.53` / `1000053`。对照 Windows test.58，工作台将输入法候选阶段与确认后的查询分开。收到 ArkUI 预编辑回调时暂停发出查询，已经在途的旧回复失效。确认或取消候选后按当前分区、筛选和排序查询。搜索框的清空按钮和组件菜单走同一入口。[Flutter 输入与查询](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L1176-L1187) · [Flutter 查询调度](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/query_coordinator.dart#L55-L91) · [ArkUI 文本回调](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-text-common/)

筛选按钮独立换行，选中背景随当前主题。收藏的「图像」「音视频」使用 Flutter 的界面译文和原查询值。右侧排序按钮独立接收点按，菜单标记当前选项。查询中、失败和空结果使用同一套工作台布局，失败时可重试，空结果时可清空关键词和筛选并回到概览。回收站继续提供已删除卡片的搜索和恢复。排序结果沿用既有 Rust 查询，调试库按反向 ID 排列的选项显示为「默认顺序」。[Flutter 筛选栏](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L2527-L2599) · [Flutter 排序菜单](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/pages/card_order.dart#L112-L144)

## 设备验证

| 场景 | 结果 |
| --- | --- |
| Pura X View2 系统拼音输入 | 屏幕显示 `xiang'fa` 和「想法」候选时，搜索框的正式文字为空。点选「想法」后，结果计数更新，点清空按钮后恢复原列表。该输入法在自己的候选区处理本次预编辑。 |
| Pura X View2 排序菜单 | 菜单勾选启动时的「自定义顺序」。排序按钮宽 240 px，工作台视口宽 1,248 px。 |
| Pura X View2 工作台查询 | 标题排序将测试卡片 Alpha 排在 Zulu 前，仅收藏只显示 Alpha。无匹配结果时显示空状态，「查看全部」恢复概览。测试结束恢复原自定义排序。 |
| Pura X View2 德语筛选栏 | 四个概览筛选按钮在窄屏上排成两行，四个按钮均完整显示且可点击。收藏显示「Bilder」「Audio / Video」，只命中纯文本测试卡的搜索切换到音视频筛选后变为空结果。 |
| TripleFold 筛选及排序入口 | 四个中文概览筛选按钮均完整显示且可点击。点击排序行左侧空白不打开菜单，点击按钮打开菜单。 |

两台均为 API26 x86_64 模拟器。验证结束后恢复简体中文，清空搜索，并将本轮建立的两张测试卡片移入回收站。ArkUI 预编辑回调交错、旧查询回复丢弃和取消预编辑后恢复由受控测试覆盖。其他输入法、物理键鼠、ARM64 运行及大库分页仍待验证。

## 构建和回归

- API26 未签名双 ABI 调试包 `dev53-final.hap` 为 32,844,269 字节，SHA-256 为 `563341A47ECC07FEECDC89AC38BC6EECE408ACB4D0DEB5E73AA9759295FEEF99`。四个原生库和 v62 逐字节一致。
- 1,414 项 ArkTS 和工具检查通过，65 个测试文件，205 项运行输入前后哈希一致。新增检查使用实际 Index 方法及查询调度，覆盖输入法替换旧选区、候选阶段更换筛选、迟到回包和清空候选。
- 构建记录、测试日志、截图和调试包位于本地 `hmos/.build/v63-workbench-search/`。

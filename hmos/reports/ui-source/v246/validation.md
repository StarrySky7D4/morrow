# v246 / dev235 工作台卡片外观和插件变更核对

`0.1.0-hmos-dev.235` · `1000235` · `codex/ArkTsUI`

## 与 Windows 源码对照

- 概览卡片使用原卡片的 Material 图标和 ARGB 颜色，详情标题沿用卡片图标。分类标签和图标按明暗主题分别调色，插件次色和自定义强调色可覆盖卡片色。空描述保留为空。HMOS 旧卡的零色值和缺少外观字段的历史记录在显示时采用默认紫色，未知图标回退到第一项。Rust 复用共享 `tasks_v2` 属性，保留原卡片数据和历史回执格式。[Flutter 卡片](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L2804-L2926) · [属性读取](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/versioned_workspace_native.dart#L173-L180)
- 侧栏标志和「新建灵感」选择与强调色对比度更高的黑色或白色。概览横幅使用 214 vp 最小高度，启用主题时为 254 vp，文案换行时背景随内容增高。[Flutter 工作台](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L2427-L2449) · [对比度](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/appearance.dart#L353-L366)
- 插件管理重新打开时可恢复同一版本的观察范围。正在等待的任务可以手动核对、取消。插件列表尚未载入或原插件已移除时，保留进行中任务的控制入口。读取结果待核对时，其他插件不能用新读取、等待或核对覆盖它。只有相同插件和包摘要才能核对原卡片和书签。修改范围清除旧的核对显示，保留实际读取回执。[Flutter 任务管理](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/plugins/channel_task_manager.dart#L456-L530)

## 验证

- Rust 主机库测试通过 303 项，默认跳过 23 项。新增测试覆盖带自定义图标和绿色的卡片经分页、收藏增量和重开资料库后的字段一致性。
- 57 项 ArkTS 模型测试通过，覆盖图标顺序、明暗混色、透明度、强调色对比度、插件切换、等待认领未启动、原范围核对和工作台目录等。
- API 26 的 Huawei_TripleFold 模拟器上，隔离包从 dev234 覆盖升级到 dev235。展开和折叠时分别以 3184 × 2232 和 1008 × 2232 打开同一张卡片及详情，横幅操作入口均在边界内。折叠截图中，透明页脚的提示语与卡片分类重叠，保留现场供后续复测。
- 在展开状态核对续读位置，改动卡片 ID 后旧核对显示消失。复核并开始观察后，关闭再打开插件管理，卡片 ID 和已确认游标与之前一致。停止观察，批准一次等待，退出并重新打开插件管理，手动核对和取消后显示「已取消等待」，再次核对游标未变化。
- 模拟器使用既有的默认色卡片。自定义颜色和异常回执由主机测试覆盖。ARM64 真机和运行中点击停止仍待实测。

## 构建

构建输入 Git 树为 `033a9b432e8c5947fa71284ba74750ff076aba95`，不含本次两份验证文档。未签名调试包 `morrow-hmos-dev235-appearance-dual-abi-unsigned.hap` 共 75,677,426 字节，SHA-256 为 `3c6b8f7e78da3733ee9c718e22486d5be3920fe5d84fdb1494e6b4253dc3f839`。已核对版本、ArkTS 编译产物、x86_64 和 ARM64 原生库。模拟器使用独立包名 `dev.morrow.hmos.changesfixture`，x86_64 原生库与标准包逐字节一致。构建、安装、截图和界面树记录保存在本地 `hmos/.build/v246-workspace-card-appearance`。

# v248 / dev237 · 迁移待办、新卡颜色与收藏

对照 Windows Flutter test.58 的 `fb901c5beeb2024ca0d0773667f943fe42e7c386`。构建前暂存树为 `0ce14ed6d7e0505eb63d5b71f8bd01aa4f3b4a3c`，不含本报告及进度索引。

## 对齐范围

- `lib/versioned_task_panel.dart` 第 494–525 行按存储版本判断旧卡能否操作。Rust 在当前卡片视图中返回经过校验的 `format_version`。来源仍为 legacy 的卡片只有明确迁移到格式 2 后才允许操作。详情、编辑器和操作回执保留卡片来源及待办 ID 校验。旧回执的可选字段继续省略。
- `lib/main.dart` 第 2977–2994、5612–5613、5921–5922 行与 `lib/plugins/versioned_workspace_native.dart` 第 173–180 行使用 ARGB。普通新建和快捷记录写入 `0xff9d87d4`。旧请求缺省颜色时保持原语义，编辑已有卡片不能借此改色。
- 对照 `lib/main.dart`、`lib/pages/component_menus.dart` 和 `lib/pages/workspace_pages.dart`，九种语言的卡片菜单和无障碍标签带标题，编辑器和详情保留短按钮文字。空正文不填占位语，删除和保存使用相应语义色。主题接管时隐藏不适用的材质菜单项，点击时再次检查。

## 验证

本机日志及截图保存在 `hmos/.build/v248-migrated-card-tasks/`。

- `create-migrated.log` 的 3 个定向测试通过。覆盖重复名称的真实 V1 到 V2 迁移、旧来源拒写、新建颜色的重开、续接、编辑和精确重放。Rust 库全量测试通过 306 项，默认忽略 23 项。归档写入失败用例输出了预期的 ZipWriter 失败日志。
- 首轮 `targeted.log` 检测到测试中途源码变化。固定暂存树后重跑 15 组相关用例，`staged-models.log` 记录 260 项通过，无失败或跳过。
- 标准未签名双 ABI 调试包 `morrow-hmos-dev237-migration-dual-abi-unsigned.hap` 共 75,739,442 字节，SHA-256 为 `21473f8d66b9ee948708b148d24ebd423dba57a95d643cb8abc1fd9f864f997d`。已校验 x86_64 与 arm64-v8a 库和构建输入。
- API 26 三折叠模拟器使用独立包 `dev.morrow.hmos.migrationfixturev248`，版本 1000237，SHA-256 为 `0bba66709411b61723a46e7a4063fcd587fb7bf3537f232d22fb483c6eed4898`。x86_64 原生库与标准包一致，未替换产品应用。
- 经设置中的 Windows 备份导入和系统选择器导入 test.58 合成样本 `win-v129.morrowbackup`，共 3 张卡片和 1 个附件。重启后 `WinV129Legacy` 的两条同名待办均待确认。分别确认已完成与未完成，三项计数依次从 0/0/2 到 1/0/1 再到 1/1/0。再次冷启动后顺序、两个 ID 和勾选状态一致。折叠时将第二条勾选再撤销，计数经过 2/0/0 回到 1/1/0，已恢复展开状态。见 `verify-decisions.log`、`verify-folded.log` 和 `ordered-ids.json`。
- 新建空正文卡片 `V248CardColor` 并从菜单收藏，标题随收藏和取消收藏动作显示。重启保留卡片 ID、收藏状态及空正文。见 `verify-create.log`。

## 待验证

折叠至 1008 × 2232 时，`folded-legacy.jpeg` 中的标题末字母单独换行，底部操作占三行。尚未在 Windows 反向打开 HMOS 新卡，尚未验证 ARM64 真机和正式签名包。

# v229 / dev219 工作台分区淡入

`0.1.0-hmos-dev.219` · `1000219` · `codex/ArkTsUI`

## Flutter 对照

分区变更时，新工作台视口以 180 ms 线性淡入。卡片结果与查询等待视图共享淡入进度，页头、卡片和快捷记录一起显示。全局工具栏、外观侧栏和悬浮页脚在视口外。原分区的滚动位置沿用现有恢复流程。同分区点击、搜索和排序继续使用当前淡入进度。 [Flutter WorkspaceViewport](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/workspace_viewport.dart#L38-L126)

新的分区切换接管动画。切入后台、页面销毁或系统打开减少动态效果时，取消当前动画并恢复完整显示。模型回归覆盖切换时长、重复选择、同页查询、迟到回调以及禁用动效。 [ArkUI 动画控制](https://developer.huawei.com/consumer/en/doc/harmonyos-references/js-apis-animator/)

## 模拟器

两台 API 26 x86_64 模拟器使用常速隔离包，从已滚动的「概览」切到「进行中」再返回。窄屏走顶部导航菜单，宽屏走侧栏。两端返回后原卡片标识和边界一致，窄屏复测点击原卡片打开详情。

| 模拟器 | 返回前后同一卡片顶部 |
| --- | ---: |
| 5555 窄屏 | 616 → 616 像素 |
| 5557 宽屏 | 575 → 575 像素 |

## 动效采样

宽屏隔离采样包只将时长从 180 ms 延长到 1,800 ms。进入「进行中」和返回「概览」各采集 18 帧，两方向各有 4 帧的目标页亮度信号处于 10% 至 90% 之间。进入页的样本为 0.202、0.394、0.598、0.771，返回页为 0.207、0.379、0.551、0.724。样本按切换前后的页面亮度归一化。常速包的帧时待测。

关闭模拟器系统「过渡动画」后，采样包仍显示淡入。诊断包在开关两种状态下分别冷启动，公开的同步和异步减少动效查询都返回 `false`。应用收到 `true` 后立即结束淡入的分支已通过模型验证。ArkUI 原生关键帧试验未取得可确认的开关联动结果。已恢复系统开关及常速隔离包，系统联动问题仍待解决。 [HarmonyOS 无障碍查询](https://developer.huawei.com/consumer/en/doc/harmonyos-references/js-apis-accessibility/#accessibilityisanimationreduceenabledsync23)

## 构建

| 未签名 HAP | 字节 | SHA-256 |
| --- | ---: | --- |
| `morrow-hmos-dev219-dual-abi-unsigned.hap` | 74,797,142 | `5ddd09a1d22a5c0281eae36e92fb86a99ab3d8f4eb596fadf4eb24388d4d7c3c` |
| `morrow-hmos-dev219-test-x86_64-unsigned.hap` | 45,167,327 | `377310eaff2ce7f0178de3ef1cd12d79989b176d1c330bfcf97f8689757c1bb5` |

1,691 项 ArkTS 和工具测试通过。标准包和常速隔离包使用同一份界面源码，核对了 186 项应用输入、424 项原生输入和两种 ABI 的 ELF 架构。包内 Rust 动态库及 C++ 运行库与 dev218 逐字节一致。正式签名与 ARM64 真机运行待验。

HAP、构建输入摘要、设备界面树和帧归档保存在本机 `hmos/.build/v229-workspace-reveal`。中断采样的设备帧校验后迁至 `D:/CodexBuilds/morrow-v229-device-captures`。

# v226 工作台浮动页脚与快捷记录

2026-12-11 · `codex/ArkTsUI` · x86_64 隔离测试包 `1000216`

## Flutter 对照

提示和歌词覆盖在滚动视口底部，跟随工作台主列的宽度。默认页脚透出画布，选择专用材质后才绘制填充、模糊和边线。快捷记录保留 22 vp 上间距和 94 vp 滚动尾部留白，发送和歌词按钮使用 48 × 48 vp 的点击区域。 [Flutter 工作台布局](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L1952-L1966) · [Flutter 页脚与材质](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/little_tips.dart#L125-L197) · [Flutter 快捷记录](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L2943-L2974)

首个浮动页脚包 `1000215` 的窄屏实测中，软键盘将快捷记录移入了页脚的命中区域，发送未触发，原输入仍在。后续包在固定软键盘显示期间隐藏页脚及其命中区域，让 ArkUI 的原生避让保留可操作的发送按钮。 [ArkUI 触摸命中规则](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/arkts-interaction-basic-principles/)

## 模拟器验证

两台 API 26 模拟器均使用同一隔离应用和各自原有的测试库。界面树记录了滚动视口和页脚下沿，单位为设备像素。

| 模拟器 | dev214 滚动下沿 | 测试包滚动下沿 | 测试包页脚下沿 |
| --- | ---: | ---: | ---: |
| 5555 窄屏 | 1,968 | 2,112 | 2,112 |
| 5557 宽屏 | 1,946 | 2,083 | 2,083 |

两端均测到一张卡片滚过页脚上沿，滚动到底后快捷记录完整位于页脚上方。宽屏收起右侧外观栏时，页脚和滚动区域的右边缘一同从 2,321 移至 3,114 像素。宽屏截图确认页脚透出默认画布。窄屏保持软键盘打开，点击发送后按完整标题查到新建卡片。重启后按同一标题读回相同卡片 ID，关闭软键盘后页脚恢复到底部。

## 构建范围

ArkTS 与工具测试 1,689 项通过，零跳过。API 26 隔离包重新编译工作台界面，核对 186 项应用输入和包内两份 x86_64 原生库。原生库逐字节复用 dev214。未签名包为 45,166,071 字节，SHA-256 为 `94a5e9d29101b08d4d9f9612e6eaa27931d7b67b93ae2761e8147cf5b0046e09`。标准双 ABI 包和 ARM64 真机验证待完成。 [HarmonyOS 预编译原生库打包](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/integrate-third-party-dlls/)

首轮构建及两端安装遇到磁盘空间不足。构建重试使用压缩后的本机测试缓存。窄屏移出 6 份已有同 SHA-256 本机副本的测试截图，宽屏将 43 份测试界面树逐份迁回本机并核对摘要。构建、设备回执和初次失败日志位于 `D:/CodexBuilds/morrow-v226-floating-footer`。

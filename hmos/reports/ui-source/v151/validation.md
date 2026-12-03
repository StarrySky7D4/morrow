# v151 / dev141 弹窗正文与底部操作布局

2026-12-04 · `0.1.0-hmos-dev.141` · `1000141` · `codex/ArkTsUI`

## 实现

- Flutter `StudioDialog` 让正文在可用高度内滚动，标题和底部操作随内容测量。鸿蒙卡片详情、草稿审阅和编辑器采用同一布局规则。草稿审阅与编辑器的底部按钮可随宽度换行。[Flutter 弹窗](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/appearance.dart#L726-L841) · [ArkUI 弹性布局](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/application-dev/reference/apis-arkui/arkui-ts/ts-universal-attributes-flex-layout.md)
- 编辑器外框由内容和高度上限决定，装饰边缘绝对定位于输入层之后并跳过触摸命中。[ArkUI 定位](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/application-dev/reference/apis-arkui/arkui-ts/ts-universal-attributes-location.md#position)

## 模拟器验证

- 在 API 26 x86_64 窄屏 5555 和宽屏 5557，分别用常规高度和测试包的 360 vp 高度上限验证详情、草稿审阅和编辑器。长卡片均可滚到最后一段，随后用「完成」返回。草稿审阅的「恢复编辑」可打开对应草稿，底部按钮在弹窗内。常规高度下，两种屏宽均可从编辑器打开和关闭正文预览。
- 宽屏常规高度下，短卡片详情约 1,749 px，短草稿审阅约 961 px。长内容时两类弹窗扩展到约 1,925 px，正文在操作区上方滚动。
- 窄屏 360 vp 下用三行标题对照 v150 和 v151。旧版「完成」的底边超出弹窗 49 px。新版正文随标题收缩，「完成」底边位于弹窗内 75 px，实点可返回工作台。

## 构建

- 1,562 项 ArkTS 模型及工具测试通过。API 26 标准包和隔离验证包均核对 165 项源码与配置输入。标准包包含 ARM64 和 x86_64，两个架构所用 Rust 静态库与 v150 的哈希一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,747,368 | `007837005d15b2d51f63c9f504efcf10c7f55b4ccf194127960445af3719205e` |
| x86_64 隔离测试 HAP | 43,512,234 | `c6741b66be10914e52d037b6000220e6606a06bcf8c8f794c37b7ff49a732cb0` |
| x86_64 三行标题测试 HAP | 43,512,346 | `e41f5f02459c6cb5fee81032fda3d0fbfe24fd4ff866f687cd4ed8a9a07227f8` |

实际软键盘升起后的布局、ARM64 真机和正式签名待验证。

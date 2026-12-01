# v54 玻璃材质切换

2026-12-02 的 HMOS 调试版为 `0.1.0-hmos-dev.44` / `1000044`。对照 Windows test.58，磨砂、超透和液体玻璃使用 360 毫秒 `easeInOutCubic` 过渡。工作台、设置、材质预览和共用弹层的玻璃颜色与模糊从当前显示值开始插值。快速切回时沿用当前帧。液体玻璃光边随强度淡入淡出，归零后卸载绘制层。已配置减少动效时直接应用目标值。[Flutter 玻璃材质](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/appearance.dart#L625-L703) · [Flutter 曲线](https://api.flutter.dev/flutter/animation/Curves/easeInOutCubic-constant.html)

## 模拟器验证

| 场景 | 实际观测 |
| --- | --- |
| TripleFold，1107 vp，磨砂切换到超透 | dev.43 的快照只采到两端。首个 dev.44 候选使用 ArkUI 属性动画，密集快照仍只有两个颜色值。最终包显式插值后，引导卡内同一采样区域的平均绿色通道经过 248.427、240.406、230.583、229.583。 |
| TripleFold，超透切换到液体玻璃 | 同位置引导卡边缘平均绿色通道经过 225.250、227.292、230.125。 |
| TripleFold，快速往返 | 液体玻璃切换到磨砂，约 195 毫秒后发出切回指令。引导卡内部采样的平均绿色通道从 231.594 升至 236.635，随后回到 231.594。普通切换中的磨砂端点为 248.427。三组顺序采样前后引导卡边界一致。 |
| Pura X View2，440 vp | 搜索框独立材质预览从 76% 调到 46%。返回并重开仍读到 76%。既有卡片详情开合通过，引导卡边界一致，工作台继续显示四份原有草稿。 |

截图验证了合成画面的颜色和光边变化。模糊参数、中断重定向、局部材质跟随和减少动效由真实 ETS 方法的回归覆盖。采样使用外部截图，单帧持续时间和帧率仍待测量。两台模拟器均为 HarmonyOS 7.0.0.106 SP1、API26 x86_64。

## 背景折射

单独的设备探测包调用 API26 的 `isImmersiveMaterialSupported()`。Pura X View2 和 TripleFold 均返回 `false`，材质等级为 `SMOOTH`。系统沉浸材质的折射路径需要支持该能力的设备验证。应用当前使用自有颜色、模糊和光边层。探测包、日志、截图和分析结果位于本地 `hmos/.build/v54-material-motion/`。[HarmonyOS 沉浸材质能力](https://developer.huawei.com/consumer/en/doc/harmonyos-references/arkts-apis-uimaterial/) · [HarmonyOS 沉浸光感](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/arkts-immersive-light-sense-overview/)

## 构建与回归

- 1385/1385 项回归通过，64 个测试文件，200 项输入执行前后摘要一致。新增检查覆盖显示值重定向、旧动画回调失效、独立材质继承、光边卸载及减少动效。
- API26 未签名调试包 `dev44-final.hap` 为 32,396,445 字节，SHA-256 为 `5F8C7418A8D053D85D22B9060163FF9CB1DB637397AFDBE3BEE4AE47345421D6`。两台模拟器已安装并验证。
- 复用现有 Rust 静态库。ARM64 SHA-256 为 `6CFE381E00BC54B2CEAA81EE0383E72F64903D98DC3728CFDCBEF4EC16016F52`，x86_64 SHA-256 为 `64C22415B028847211D96DAD35DF222CB71A50F7694FA8C94C937D418DD02868`。

# v52 外观及材质滑块

2026-12-02 的 HMOS 调试版为 `0.1.0-hmos-dev.42` / `1000042`。外观设置、组件材质和色彩罗盘共用七种轨道和滑块形状。新拟态轨道增加内凹阴影，粗野主义使用直轨和错位阴影，工业风的方形滑块包含竖向强调线。更换风格时从当前显示形状开始，在 180 毫秒内过渡。系统启用减少动效时直接应用目标形状。[Flutter 滑块样式](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/animated_slider_style.dart)

ArkUI 原生 Slider 接收点击、拖动、键盘和辅助功能事件。全局值在拖动时更新预览，手势结束时通过已有外观偏好流程保存。组件材质和色彩罗盘继续使用各自的确认按钮。磨砂不透明度以 1 个百分点在 20%–100% 间调整，立体深度每次调整 2 个百分点，画布和组件的模糊范围分为 100 步。[Flutter 外观设置](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L3440-L3560) · [Flutter 组件材质](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/component_material_page.dart#L413-L440) · [HarmonyOS Slider](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-basic-components-slider/)

## 模拟器验证

| 设备 | 实际观测 |
| --- | --- |
| Pura X View2，440 vp | 最终包上点击磨砂不透明度轨道两端，分别得到 20% 和 100%。指针拖到 53%，退出进程并重开后读回 53%。恢复原来的 76%，滚动草稿列表核对四条原草稿标识。 |
| TripleFold，1107 vp | 首个候选在相同 76% 值采集七种样式，截图可分辨内凹轨道、圆形和方形滑块、偏置阴影及工业风竖线。首次点击滑块后右方向键未更新数值。最终包复查扁平和工业风，点选深度 118% 后右方向键调整至 120%，应用重启后读回 120%。 |

两台设备均为 HarmonyOS 7.0.0.106 SP1、API26 x86_64。日志、截图和裁切对照保存在本地 `hmos/.build/v52-appearance-sliders/`。系统减少动效开关实测、物理键鼠、读屏、深色主题逐控件像素和 ARM64 真机待验证。

## 构建与回归

- 最终源码回归 1382/1382 项通过，64 个测试文件，198 项输入执行前后摘要一致。新增检查覆盖七种样式参数、动画中断和减少动效、拖动期间预览和松手保存、键盘单次变更、组件草稿隔离。
- API26 未签名调试包 `dev42-final.hap` 为 32,339,182 字节，SHA-256 为 `2DC047CFA2D081C38EA9EE1CB973D77C3D9331FAE87EE480F5BF986D456C6B66`。已安装于两台模拟器。
- 复用已验证的双 ABI Rust 静态库。ARM64 SHA-256 为 `6CFE381E00BC54B2CEAA81EE0383E72F64903D98DC3728CFDCBEF4EC16016F52`，x86_64 SHA-256 为 `64C22415B028847211D96DAD35DF222CB71A50F7694FA8C94C937D418DD02868`。

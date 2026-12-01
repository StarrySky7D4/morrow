# v57 随身听歌曲封面

2026-12-02 的 HMOS 调试版为 `0.1.0-hmos-dev.47` / `1000047`。点击当前曲目的封面或播放列表内的「封面」即可选择 PNG、JPEG 或 WebP。图片在 48 vp 的圆角区域内居中裁切。曲目没有可用封面时显示唱片图标。[Windows 随身听的封面入口与样式](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/music/music_panel.dart)

选择器返回图片后，HMOS 共用图片仓库通过原有 Rust 文件复制接口保存原件，核对完整 SHA-256 并试解码。Rust 曲库将图片引用提交到打开选择器时的曲目。恢复图片时再次核对大小和 SHA-256。[HarmonyOS 文件选择器](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/select-user-file)

首个候选包在设备上成功保存了原件和曲目引用，卡片仍显示唱片图标。封面地址从按值传给构建函数改为由界面直接读取，再用地址区分图片节点。失败的封面更新保留先前已核对的封面。[ArkUI 构建函数的状态更新](https://developer.huawei.com/consumer/en/doc/doccenter-capabilities/arkts-builder/)

## 模拟器验证

| 场景 | 最终包结果 |
| --- | --- |
| TripleFold 两处选图入口 | 点击封面选红色 PNG，播放卡片显示红色。再通过播放列表的「封面」换成蓝色 PNG，截图中心的平均 RGB 从 `224,77,88` 变为 `26,110,229`。两张截图里的封面均为 138×138 像素。 |
| TripleFold 切歌 | 使用上一首和下一首切换。第二首仍显示唱片图标，切回第一首恢复蓝色封面。 |
| TripleFold 重启恢复 | 从 Download 移除本次测试用的蓝色 PNG，再结束进程并启动。第一首封面保持 `26,110,229`。 |
| Pura X View2 升级 | 安装最终包，系统读回版本 `1000047` 并打开工作台概览。 |

两台设备均为 API26 x86_64 模拟器。本轮选图实测为 PNG。JPEG、WebP 的设备场景、ARM64 运行和正式签名仍待验证。

## 构建与回归

- 208 项 Rust 测试通过，默认套件有 20 项忽略。新增覆盖曲目封面引用持久化、原操作重试和无效文件名拒绝。
- 1391 项 ArkTS 和工具回归通过，覆盖 64 个测试文件，202 项输入的摘要在执行前后一致。新增检查覆盖封面原件的复制与核对、替换未提交时保持旧图、重启恢复、损坏原件回退，以及文件选择期间切歌后沿用原曲目。
- 双 ABI API26 调试包 `dev47-final.hap` 为 32,593,281 字节，SHA-256 为 `B9FB75CD218CA0CDE095085E4375053E2671DB0370839497840CFD90FEBB7632`。x86_64 Rust 静态库 SHA-256 为 `F4E9E059F2B8BB86042C766429366D9ABC21E95FECC45D00B27474FA9CF4E69D`，ARM64 为 `695A2C259048CBB4FF5CC6A4A91C93C758336A15FBB0D3E4C02812A8D5FBA489`。日志与截图位于本地 `hmos/.build/v57-track-artwork/`。

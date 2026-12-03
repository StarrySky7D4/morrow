# v139 / dev129 编辑器标题焦点

2026-12-03 · `0.1.0-hmos-dev.129` · `1000129` · `codex/ArkTsUI`

## 实现

- 「新建灵感」、`Ctrl+N` 和首次编辑已保存的卡片共享标题自动聚焦。请求只消费一次，且只适用于当前可编辑视图。用户可以直接用实体键盘打字，也可以点击标题打开软键盘。[Flutter 新建入口](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L4679-L4696) · [Flutter 既有卡片入口](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L5220-L5235) · [Flutter 标题输入](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6402-L6409)
- 保留的草稿沿用原有输入与选区恢复流程。快捷记录继续直接保存。[Flutter 草稿恢复](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L4864-L4876)

## 验证

- API 26 x86_64 窄屏模拟器 5555 和宽屏模拟器 5557 上，v138 的点击新建与首次编辑均未聚焦标题。安装 v139 隔离包后，两处入口和 `Ctrl+N` 都把焦点给到标题，实体键盘输入成功。窄屏试运行先遇到列表裁剪，将卡片和草稿项滚入可见区域后完成验证。
- 两台模拟器均保留了对示例卡片的标题修改。重启应用后从卡片详情再次编辑，以及从草稿列表选择「恢复编辑」，都能读回修改后的标题。两条恢复路径的初始标题焦点均为空。宽屏复测选区时，系统输入法确认页中断了键盘导航，设备端的选区重放待验证。
- 1,543 项 ArkTS 模型与工具测试通过。回归覆盖当前编辑器的单次焦点请求、已有字段焦点、首次编辑、快捷记录与草稿恢复。
- 标准包和隔离包均完成 API 26 构建。核对 163 个构建输入，隔离包沿用专用调试应用标识并增加一张合成卡片。ARM64 与 x86_64 的 Rust 静态库与 v138 逐字节一致。

| 调试包 | 字节 | SHA-256 |
| --- | ---: | --- |
| 标准未签名 HAP | 72,601,821 | `d9f2878cefb343907cc0ec5c0f5cde25cee5d9c3a86a595316271836d1c74b4d` |
| 隔离测试 HAP | 72,603,780 | `11a3d3db6e611e72f6b5f9978479ebd47f2e0fa809c3dbff4f8102dc8d313734` |

ARM64 真机与正式签名待验证。

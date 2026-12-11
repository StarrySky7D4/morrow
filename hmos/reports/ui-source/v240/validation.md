# v240 / dev230 卡片编辑键鼠输入

`0.1.0-hmos-dev.230` · `1000230` · `codex/ArkTsUI`

## Flutter 对齐

- 对照 Windows Flutter `test.58` 的标题焦点、正文、实验字段及待办表单。`dev229` 在宽屏通过 `Ctrl+N` 打开新卡后可自动聚焦标题。随后用鼠标点击标题或正文都会出现小艺输入法授权页，编辑器离开前台。[Flutter 标题](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6402-L6410) · [Flutter 正文](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6066-L6085) · [Flutter 实验字段](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/main.dart#L6517-L6544) · [Flutter 待办表单](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/lib/versioned_task_panel.dart#L499-L557)
- 鸿蒙在宽度达到 1050 vp 时沿用工作台的键鼠模式。标题、正文、实验字段、新卡待办、已保存卡片追加待办及重命名共用该模式。编辑器、可写详情和重命名弹窗可通过键盘图标切换本次运行的软键盘模式。输入仍通过原有草稿、选区与 Rust 卡片事务处理。[工作台键鼠模式](../v239/validation.md)

## 已验证

- 230 项定向测试通过，覆盖编辑器原生输入、草稿和待办模型、待办确认集成及工作台位置。双 ABI 标准包和 x86_64 隔离包完成构建，并核对输入摘要和包内原生库。
- 两台 x86_64 模拟器均已安装 `1000230`。宽屏 `5557` 复测鼠标聚焦标题、输入按键、正文选区替换、两个实验字段和新卡待办。冷启动后搜索并打开卡片 `34c50ced-cd33-458d-9921-e58b0c6ddecc`，读到保存的正文、假设、结论及新卡待办。
- 在同一张已保存卡片中通过详情追加待办并重命名，再进入编辑器修改正文。再次冷启动读回修改后的正文和原待办 `bec39dd5-1175-4db5-bf47-cd114c42ccd9`。
- 窄屏 `5555` 点按标题和正文均可唤起系统软键盘。按返回键收起键盘后，编辑器仍可操作并可正常关闭。
- 宽屏可在编辑器内切回键鼠模式。显式启用软键盘并点击标题会进入小艺输入法授权页。授权后输入、物理键鼠及 ARM64 真机签名安装待验证。

## 产物

标准未签名双 ABI HAP 为 `morrow-hmos-dev230-dual-abi-unsigned.hap`，共 75,005,265 字节，SHA-256 为 `fff9b4a0f47297c0f8aa2b9489837590b75f990f74137c3689855a3a4a8a121e`。构建输入、两份 HAP 校验及设备记录在 `hmos/.build/v240-card-editor-keyboard`。为给构建腾出空间，无损压缩了 18 个旧构建缓存文件，压缩前后长度与 SHA-256 一致。

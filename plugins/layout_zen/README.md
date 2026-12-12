# 禅意阅读 · 独立布局插件（`morrow.ui.layout.v1`）

标准 Morrow `.morrowplugin` 零权限纯转换 Wasm 插件，ID 为 `org.morrow.layout.zen`。

- **入口协议**：`layout.describe`（`morrow.ui.layout.request.v1` → `morrow.ui.layout.v1`，上限 16 KiB）。
- **权限**：零内容、零网络、零文件系统权限；与主题插件（`theme.describe`）、效果插件（`effect.describe`）正交互斥，互不覆盖。
- **窄屏兜底**：窗口宽度 `< 760px` 时，宿主自动回退为原生响应式移动导航布局。

## 打包

统一使用 `.morrowplugin` 格式打包，运行仓库脚本即可生成并校验 `build/ui-plugins/bundle/morrow-layout-zen-0.2.0.morrowplugin`：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/build_ui_plugins.ps1
```

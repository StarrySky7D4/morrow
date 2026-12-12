# 轻雾省电 · 独立效果与材质插件（`morrow.ui.effect.v1`）

标准 Morrow `.morrowplugin` 零权限纯转换 Wasm 插件，ID 为 `org.morrow.effect.eco-glass`。

- **入口协议**：`effect.describe`（`morrow.ui.effect.request.v1` → `morrow.ui.effect.v1`，上限 16 KiB）。
- **权限**：零内容、零网络、零文件系统权限，也不携带可执行原生 Shader；通过参数化开关控制宿主模糊采样、液态折射、背景颗粒、光球绘制与动效倍率。
- **叠加性**：与主题插件（`theme.describe`）和布局插件（`layout.describe`）正交互斥，可同时启用。

## 打包

统一使用 `.morrowplugin` 格式打包，运行仓库脚本即可生成并校验 `build/ui-plugins/bundle/morrow-effect-eco-glass-0.1.0.morrowplugin`：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/build_ui_plugins.ps1
```

# Morrow UI 插件规范与 Figma 制作指南

Morrow 支持 **三类正交的零权限声明式 UI 插件**。三类插件在 `Registry` 中各自独立互斥（同时可启用 **1 个主题 + 1 个布局 + 1 个效果/材质**），并均以纯转换 Wasm（`wasm32-unknown-unknown`）形式打包为 `.morrowplugin`，不携带可执行 Dart/JS 代码或原生 GLSL 着色器。

---

## 一、三类 UI 插件契约与上限

| 类别 | Transform Handler | Input Type | Output Type | 负载上限 | 参考实现 |
|---|---|---|---|---|---|
| **主题插件（Theme）** | `theme.describe` | `morrow.ui.theme.request.v1` | `morrow.ui.theme.v1` | `16 KiB`（可选 `theme.artwork` WebP `<= 1 MiB`、`<= 2048×2048`） | [plugins/mid_autumn](../plugins/mid_autumn/README.md) |
| **布局插件（Layout）** | `layout.describe` | `morrow.ui.layout.request.v1` | `morrow.ui.layout.v1` | `16 KiB` | [plugins/layout_zen](../plugins/layout_zen/README.md) |
| **效果插件（Effect）** | `effect.describe` | `morrow.ui.effect.request.v1` | `morrow.ui.effect.v1` | `16 KiB` | [plugins/effect_eco_glass](../plugins/effect_eco_glass/README.md) |

---

## 二、JSON Schema 规范

### 1. 主题 `morrow.ui.theme.v1`

- 必需字段：`schemaVersion: 1`、`id`、`name: {zh, en}`、`description: {zh, en}`、`caption: {zh, en}`、`light`、`dark`。
- `light` / `dark` 均需包含 7 个 `#RRGGBB` 色值（`background`、`surface`、`ink`、`muted`、`accent`、`secondary`、`line`）和 `radius`（`0..32`）。
- 可选 `artwork: {bytes, sha256, width, height}`，由 `theme.artwork` 按 32 KiB 小端偏移分块返回。

### 2. 布局 `morrow.ui.layout.v1`

```json
{
  "schemaVersion": 1,
  "id": "org.example.layout.custom",
  "name": { "zh": "自定义布局", "en": "Custom Layout" },
  "description": { "zh": "说明文字", "en": "Description" },
  "railPosition": "left",
  "railExpandedWidth": 236,
  "railCompactWidth": 68,
  "inspectorSide": "right",
  "inspectorWidth": 320,
  "headerStyle": "full",
  "showHero": true,
  "showCornerTips": true,
  "showFooterOverlay": true,
  "showWorkspacePulse": true,
  "cardDensity": "balanced",
  "maxGridColumns": 3,
  "contentMaxWidth": 0,
  "cardGap": 14,
  "pagePadding": 20,
  "inspectorModules": ["quick-capture", "timer", "schedule", "countdown", "automation", "scratchpad"]
}
```

**字段边界与宿主红线**：
- `railPosition`: `"left" | "right"`；`railExpandedWidth`: `180..300`；`railCompactWidth`: `56..84`
- `inspectorSide`: `"right" | "left"`；`inspectorWidth`: `260..420`
- `headerStyle`: `"full" | "compact" | "minimal"`；`cardDensity`: `"comfortable" | "balanced" | "compact"`
- `maxGridColumns`: `1..4`；`contentMaxWidth`: `0`（不限宽）或 `800..2400`；`cardGap`: `8..24`；`pagePadding`: `8..32`
- `inspectorModules`: 非空去重子集，仅允许 `quick-capture`、`timer`、`schedule`、`countdown`、`automation`、`scratchpad`
- **窄屏兜底**：窗口宽度 `< 760px` 时宿主强制切回内置移动响应式导航，忽略桌面布局覆盖。

### 3. 效果与材质 `morrow.ui.effect.v1`

```json
{
  "schemaVersion": 1,
  "id": "org.example.effect.custom",
  "name": { "zh": "自定义效果", "en": "Custom Effect" },
  "description": { "zh": "说明文字", "en": "Description" },
  "performanceTier": "balanced",
  "visualStyle": "fluent",
  "styleDepth": 1.0,
  "blurScale": 1.0,
  "maxBlurSigma": 10.0,
  "shadowIntensity": 1.0,
  "enableBackdropBlur": true,
  "enableLiquidRefraction": true,
  "enableAmbientGrain": true,
  "enableAmbientGlow": true,
  "enableHeroOrb": true,
  "enableHoverLift": true,
  "motionScale": 1.0,
  "componentOverrides": {
    "navigation": { "enabled": true, "blur": 12, "opacity": 0.85 }
  }
}
```

**字段边界**：
- `performanceTier`: `"high" | "balanced" | "eco"`
- `glassMode`（可选）: `"frosted" | "clear" | "liquid"`；`visualStyle`（可选）: `"flat" | "neumorphism" | "paper" | "clay" | "fluent" | "brutalist" | "industrial"`
- `styleDepth`: `0..2`；`blurScale`: `0..1.5`；`maxBlurSigma`: `0..24`；`surfaceOpacity`（可选）: `0.15..1.0`；`shadowIntensity`: `0..1.5`；`motionScale`: `0..1.5`
- `componentOverrides`（可选，最多 32 项）：键为组件槽位 ID（如 `navigation`、`search`、`hero`、`quick-capture`、`appearance`、`footer`、`card:<id>`），值格式与 `ComponentMaterial` 一致（自动校验禁止 `followComponent` 循环引用）。

---

## 三、在 Figma 中制作与导出工作流

1. **主题**：在 Figma 建立包含 `Light` / `Dark` 两个 Mode 的 Variable Collection，命名精确匹配 `background`、`surface`、`ink`、`muted`、`accent`、`secondary`、`line`、`radius`；插画导出 `<= 1536×1024`（最大 `2048×2048`）PNG 后压为 WebP（`<= 1 MiB`）。
2. **布局**：在 `1440×900` 桌面画板放置固定命名的工作台区域（`navigation`、`header`、`hero`、`grid`、`inspector`、`footer`），调整宽度与显隐后映射为 `layout.json`。
3. **效果/材质**：在 Figma 调好 Background Blur、Fill Alpha、Shadow 与圆角层次，映射为 `effect.json` 参数；低配/省电方案将 `performanceTier` 设为 `"eco"` 并关闭 `enableBackdropBlur` 与 `enableLiquidRefraction`。
4. **一键导出当前工作台 JSON 模板**：在应用「外观 → UI 插件与性能」中点击 **导出当前 JSON 规范**（`ui-plugin-copy-spec`），即可复制当前生效的 `theme` / `layout` / `effect` 三合一模板到剪贴板，作为 Figma 调优或 `.morrowplugin` 打包起点。
5. **打包为统一 `.morrowplugin` 格式**：内置示例布局与效果插件可通过 `powershell -NoProfile -ExecutionPolicy Bypass -File tool/build_ui_plugins.ps1` 编译 Wasm 并封装为 `.morrowplugin`；外部开发者可使用 `workbench_host/examples/package_ui_plugin.rs` 或 `tool/morrow_plugin.py` 产出 `.morrowplugin`。

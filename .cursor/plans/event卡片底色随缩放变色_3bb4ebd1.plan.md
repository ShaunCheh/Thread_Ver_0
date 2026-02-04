---
name: Event卡片底色随缩放变色
overview: 在缩放开始(zoomScale<1)时，让每个 Event 矩形的背景与边框颜色开始向其类型标签(cue=橙/move=绿)过渡，并且与圆圈的 fadeEnd 映射保持一致：使用同一个 decorVisibility 计算进度，到阈值后固定为标签色。
todos:
  - id: evententity-split
    content: 在 `EventEntity.swift` 拆分背景/内容绘制，并实现 cue/move 目标色与 RGBA 插值（含 alpha），同时让旧 draw 仍可用
    status: pending
  - id: worldlist-callsite
    content: 在 `EventListCanvasWorldList.swift` record 绘制处改为先画背景再画内容，tintProgress=clamp01(1-decorVisibility)，保持与圆圈 fadeEnd 同步
    status: pending
  - id: lint-check
    content: 对改动文件运行静态检查，确认无新 lints
    status: pending
---

## 目标与约束

- 目标：当 `zoomScale < 1.0` 开始缩小时，Event 卡片的**背景填充色 + 边框色**随缩放变化，最终变成与该卡片 `cue/move` 标签 pill 的底色**完全一致（含 alpha=0.9）**。
- 同步性：颜色变化必须与圆圈消失使用同一条映射链路（`eventListDecorVisibility`/`fadeEnd`），即使用 `decorVisibility` 计算进度，到阈值后固定为最终颜色。
- 分层：采用你选的**方案C**，将 `EventEntity` 拆为“背景层”与“内容层”（文本/标签等），由上层在绘制 record 行时先画背景再画内容，确保层级正确。

## 代码落点（关键文件）

- `Thread_Ver_0/EventMap/EventEntity.swift`
- 新增：`drawBackground(record:in:context:tintProgress:)` 与 `drawContent(record:in:context:dateHeader:)`（iOS/macOS 各自实现）。
- 现有 `drawIOS/drawMacOS` 改为组合调用：先 `drawBackground(..., tintProgress: 0)` 再 `drawContent(...)`，保持其他潜在调用方兼容。
- 颜色策略：
  - base fill/stroke：沿用当前实现（iOS `systemGray6`/`systemGray4`；macOS 现有灰底/边框）。
  - target fill/stroke：复用标签 pill 的 `tagBgColor`（cue=橙，move=绿，`alpha=0.9`）。
  - 插值：对 RGBA 做线性插值（包含 alpha），确保 `tintProgress=1` 时**完全等于** `tagBgColor`。
- `Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift`
- 在 `drawVisibleItems`、`drawPinnedOverlays`、anchored/pinned 绘制 record 的位置，把 `EventEntity.draw(...)` 替换为：
  - `let tintProgress = clamp01(1 - decorVisibility)`
  - `EventEntity.drawBackground(..., tintProgress: tintProgress)`
  - `EventEntity.drawContent(...)`
- 仍保留右侧圆圈装饰绘制 `drawRecordDecor(..., decorVisibility:)` 不变，这样颜色进度与圆圈 fade/scale 由同一个 `decorVisibility` 驱动。

## 验证方式（不依赖 Xcode 编译）

- 静态检查：对修改过的文件跑 lints（`EventEntity.swift`、`EventListCanvasWorldList.swift`）。
- 逻辑核对：确认 `tintProgress` 与圆圈一致：
- `zoomScale>=1` → `decorVisibility=1` → `tintProgress=0`（保持原底色）
- `zoomScale<=fadeEnd` → `decorVisibility=0` → `tintProgress=1`（变为标签底色，且固定）

## 风险与规避

- 动态色转 RGBA：iOS/macOS 的系统色可能不是直接 RGB 表示；实现中会在 drawBackground 内做安全的 RGB 提取/转换，失败时回退到“直接用 base/target”避免崩溃。
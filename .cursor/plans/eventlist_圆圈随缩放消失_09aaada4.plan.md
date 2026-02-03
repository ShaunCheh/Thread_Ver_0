---
name: EventList 圆圈随缩放消失
overview: 实现方案A：当列表缩放比例 zoomScale < 1.0 时，右侧装饰圆圈按各自圆心缩小并淡出直至消失，同时同步禁用圆圈相关命中/拖拽连线，避免“不可见但可点击”。
todos:
  - id: add-visibility-plumbing
    content: 在 `EventListCanvasWorldList` 的 `drawVisibleItems/drawPinnedOverlays/drawRecordDecor` 增加 `decorVisibility` 参数并实现“以圆心缩放+淡出”的绘制 helper
    status: pending
  - id: propagate-from-zoomscale
    content: 在 `EventList.swift` 的 iOS/macOS 绘制分支里基于 `zoomScale` 计算 `v` 并下传给 world list 绘制函数
    status: pending
  - id: sync-hit-testing
    content: 在 iOS/macOS 的圆圈命中检测与 `circleCenter`/连线绘制逻辑中使用同一 `v` gate，避免不可见但可交互
    status: pending
---

# EventList 右侧圆圈随缩放消失（方案A）

## 目标

- 当 `zoomScale < 1.0`（一旦开始缩放）时，Event 行矩形最右侧的装饰圆圈（绿/红/橙/蓝及蓝圈数字）逐渐缩小并淡出，最终不可见。
- 同步处理交互：圆圈不可见时不应被命中，不应绘制绿圈拖拽虚线与相关高亮。

## 关键现状与切入点

- 圆圈绘制在 [`Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift`](Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift) 的 `drawRecordDecor(...)` 内，通过 `context.fillEllipse(...)` 绘制（`.iOSFull/.iOSAnchored/.macCompact`）。
- 调用点在 [`Thread_Ver_0/EventMap/EventList.swift`](Thread_Ver_0/EventMap/EventList.swift) 的两个 draw 分支里：`EventListCanvasWorldList.drawVisibleItems(... recordDecorStyle: .iOSFull)` 与 `drawPinnedOverlays(... pinnedDecorStyle: .iOSFull, anchoredDecorStyle: .iOSAnchored)`。
- 圆圈交互命中在 `EventListDrawView`（iOS）和 `EventListDrawViewMac`（macOS）中：`checkCircleTap/checkRedCircleTap/checkEditCircleTap/checkBlueCircleTap`，以及连线需要的 `circleCenter(for:in:)`。

## 方案A实现要点

- **单一真源**：在 `EventListDrawView`/`EventListDrawViewMac` 内根据 `zoomScale` 计算 `decorVisibility v ∈ [0,1]`，用于同时驱动：
  - **绘制**：对每个圆点以圆心为中心做 `scale(v)`，并 `alpha=v`（淡出）。
  - **交互**：当 `v` 足够小（例如 `v <= 0.001`）时，所有圆圈命中函数直接返回 `nil`；`circleCenter` 也返回 `nil`，从根因上杜绝“看不见但可点/可连线”。
- **曲线/阈值**：为满足“缩放一开始就消失”，使用一个很窄的过渡区间（可调常量），例如：
  - `fadeStart = 1.0`（100%）
  - `fadeEnd = 0.995`（缩小 0.5% 后视为完全消失）
  - `v = smoothstep(fadeEnd...fadeStart, zoomScale)`，并 clamp 到 0..1

## 具体改动（文件级）

### 1) `EventListCanvasWorldList` 支持传入 visibility

- 文件：`Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift`
- 修改：
  - 给 `drawVisibleItems(...)` 增加参数 `decorVisibility: CGFloat`，并传给 `drawRecordDecor(...)`
  - 给 `drawPinnedOverlays(...)` 增加参数 `decorVisibility: CGFloat`，并传给 `drawRecordDecor(...)`
  - `drawRecordDecor(...)` 增加参数 `decorVisibility v`，在 `v` 很小时 early-return。
  - 引入一个小 helper（私有）来画单个圆：
```swift
// Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
private static func fillScaledCircle(
    context: CGContext,
    center: CGPoint,
    radius: CGFloat,
    color: CGColor,
    visibility v: CGFloat
) {
    guard v > 0.001 else { return }
    context.saveGState()
    context.setAlpha(v)
    context.translateBy(x: center.x, y: center.y)
    context.scaleBy(x: v, y: v)
    context.translateBy(x: -center.x, y: -center.y)
    context.setFillColor(color)
    context.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    context.restoreGState()
}
```

- 蓝圈数字：在相同的 `saveGState + translate/scale` 作用域内绘制，确保文字也以圆心缩放并淡出。

### 2) `EventList` draw 调用点把 zoomScale 映射为 v 并下传

- 文件：`Thread_Ver_0/EventMap/EventList.swift`
- 在 iOS draw 分支与 macOS draw 分支（两处 `drawVisibleItems` / `drawPinnedOverlays`）附近：
  - 计算 `let v = decorVisibility(for: zoomScale)`
  - 调用 `EventListCanvasWorldList.drawVisibleItems(..., decorVisibility: v, ...)`
  - 调用 `EventListCanvasWorldList.drawPinnedOverlays(..., decorVisibility: v, ...)`
```swift
// Thread_Ver_0/EventMap/EventList.swift
private func decorVisibility(for zoomScale: CGFloat) -> CGFloat {
    let fadeStart: CGFloat = 1.0
    let fadeEnd: CGFloat = 0.995
    if zoomScale >= fadeStart { return 1 }
    if zoomScale <= fadeEnd { return 0 }
    let t = (zoomScale - fadeEnd) / (fadeStart - fadeEnd) // 0..1
    let x = max(0, min(1, t))
    return x * x * (3 - 2 * x) // smoothstep
}
```


> 放置位置：优先放到各自的绘制视图类里（`EventListDrawView` / `EventListDrawViewMac`），这样命中检测也能复用同一逻辑；若放到外层，则需重复实现或传递。

### 3) 交互一致性：圆圈不可见时禁用命中与连线

- 文件：`Thread_Ver_0/EventMap/EventList.swift`
- iOS：在 `EventListDrawView` 内
  - `checkCircleTap/checkRedCircleTap/checkEditCircleTap/checkBlueCircleTap` 开头：`guard decorVisibility(for: zoomScale) > 0.001 else { return nil }`
  - `circleCenter(for:in:)`：同样 gate，返回 `nil`
  - 绿圈拖拽连线/高亮绘制块：当 `v <= 0.001` 时直接跳过（避免“无圆圈但仍画虚线/高亮”）
- macOS：在 `EventListDrawViewMac` 内对应的 `check*` 与 `circleCenter`/`circleIndexAt` 做同样 gate。

## 验证方式（不加新文档）

- 手动：
  - 缩放到 99.9%：圆圈开始缩小淡出
  - 缩放到 ≤99.5%：圆圈完全消失
  - 圆圈消失时：点击/拖拽圆圈无响应；绿圈拖拽虚线与相关高亮不出现
  - 缩放回 100%：圆圈正常出现并可点击
- 编译与静态检查：对修改的 Swift 文件跑一次诊断（仅限变更文件）。
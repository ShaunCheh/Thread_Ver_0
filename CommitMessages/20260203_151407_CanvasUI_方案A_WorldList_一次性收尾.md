20260203_151407_CanvasUI_方案A_WorldList_一次性收尾

## 范围
- **目标**：按 CanvasUI 方案A，把 EventList 的 world-list（虚拟化渲染 + pinned/anchored 悬浮 + 连线/高亮 overlay）收敛为可复用模块，并把 macOS 与 iOS 行为对齐；同时修复本轮重构引入的编译问题（重复声明/平台 API 误用/closure 捕获规则）。
- **涉及平台**：iOS + macOS

## 关键结论（修改前 vs 修改后）
- **修改前**
  - iOS 与 macOS 的 world-list 绘制与交互分叉明显：macOS 缺少 pinned/anchored/连线/overlay 等能力，且两端很多逻辑散落在 `EventList.swift` 的大段 `draw`/命中/手势处理中。
  - 顶部 HUD 与列表 world 绘制的分区已经完成，但 world-list 的“虚拟化主循环/悬浮层/高亮层”仍存在大量重复代码。
- **修改后**
  - 把 world-list 的“虚拟化主循环 + 悬浮层绘制 + overlay/连线绘制工具”集中到 `EventListCanvasWorldList`。
  - 统一 iOS/macOS 的“日期Header + Record 行”显示模型为 `EventListDisplayItem`。
  - 把锚定/连线/选中等交互核心模型抽为跨平台共享（`AnchorEdge / CircleLineState / LinkingState / AnchorLayer`）。
  - macOS 端补齐：pinned/anchored 悬浮绘制、连线/overlay 绘制、红/橙/蓝圈命中、绿圈拖拽连线（mouseDown/Dragged/Up 语义对齐 iOS）。

## 新增文件

### 1) 统一 display model（日期 header 行 + record 行）

```10:14:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventListDisplayItem.swift
/// 用于“日期 Header 行 + Record 行”的统一显示模型
enum EventListDisplayItem: Equatable {
    case dateHeader(String)   // yyyy-MM-dd
    case record(Int)          // records 的原始索引
}
```

### 2) 统一交互模型（iOS/macOS 共享）

```11:49:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventListInteractionModels.swift
/// 顶/底/无：用于锚定行的贴边状态
enum AnchorEdge { case none; case top; case bottom }

/// 圆圈拖拽连线状态（“绿圈连线”会话内使用）
struct CircleLineState {
    let circleRecordUUID: String
    var touchPoint: CGPoint
    var lastHapticTargetUUID: String? = nil
}

struct LinkingState { var mode: LinkingMode; var sourceUUID: String; var greenTouchCount: Int }
struct AnchorLayer { let type: AnchorLayerType; let uuid: String }
```

## CanvasUI/World 基础设施（方案A）

### 1) world <-> screen transform（统一缩放/平移/分区视口）

```11:52:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/CanvasWorld.swift
struct CanvasWorldTransform {
    var camera: CanvasCamera2D
    var viewport: CanvasViewport

    func applyToContextForWorldDrawing(_ ctx: CGContext) {
        ctx.translateBy(x: viewport.screenRect.minX, y: viewport.screenRect.minY)
        let s = max(camera.scale, 0.0001)
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: -camera.offsetWorld.x, y: -camera.offsetWorld.y)
    }
}
```

### 2) world 绘制“统一入口”：clip + transform + drawWorld

```11:31:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/CanvasWorldRenderer.swift
func canvasWithWorldContext(
    _ ctx: CGContext,
    transform: CanvasWorldTransform,
    clipRectScreen: CGRect,
    drawWorld: (CGContext) -> Void
) {
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.clip(to: clipRectScreen)
    ctx.saveGState()
    defer { ctx.restoreGState() }
    transform.applyToContextForWorldDrawing(ctx)
    drawWorld(ctx)
}
```

## WorldList 组件化（核心）

### 1) 虚拟化主循环抽离（日期Header + Record 行）
- **修改前**：`EventList.swift` 中 iOS/macOS 分别存在 `for displayItems.enumerated()` 的长循环，平台差异多、难复用。
- **修改后**：统一改为调用 `EventListCanvasWorldList.drawVisibleItems(...)`，由组件完成“只绘制可见 item”的虚拟化循环。

```202:255:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
static func drawVisibleItems(
    context: CGContext,
    drawingBoundsWorld: CGRect,
    topWorld: CGFloat,
    bottomWorld: CGFloat,
    displayItems: [EventListDisplayItem],
    displayBaseMinY: [CGFloat],
    dateHeaderHeight: CGFloat,
    recordDecorStyle: RecordDecorStyle,
    records: [Record],
    indentWorldForRecordIndex: (Int) -> CGFloat,
    contentRectForRecordIndex: (Int, CGRect, CGFloat) -> CGRect?,
    contentOffsetWorld: CGFloat,
    anchoredEdgeIsPinned: (Int) -> Bool,
    pinnedTopContains: (Int) -> Bool,
    pinnedBottomContains: (Int) -> Bool
) -> (visibleCount: Int, skippedCount: Int) {
    // ... 虚拟化：只绘制 topWorld~bottomWorld 可见部分 ...
}
```

### 2) pinned/anchored 悬浮绘制抽离
- **修改前**：iOS 在 `EventList.swift` 中存在 3 段悬浮绘制（pinnedTop / pinnedBottom / anchored）重复画卡片+右侧圆圈。
- **修改后**：统一走 `EventListCanvasWorldList.drawPinnedOverlays(...)`。

```28:75:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
static func drawPinnedOverlays(
    context: CGContext,
    drawingBoundsWorld: CGRect,
    pinnedTopIndices: [Int],
    pinnedBottomIndices: [Int],
    anchoredIndex: Int?,
    anchoredEdgeIsPinned: Bool,
    records: [Record],
    pinnedDecorStyle: RecordDecorStyle,
    anchoredDecorStyle: RecordDecorStyle,
    pinnedTopRect: (_ recordIndex: Int, _ stackOffset: Int) -> CGRect,
    pinnedBottomRect: (_ recordIndex: Int, _ stackOffset: Int) -> CGRect,
    anchoredRect: (_ recordIndex: Int) -> CGRect
) { /* ... */ }
```

### 3) overlay/连线的通用绘制工具抽离
- **修改前**：iOS 在 `EventList.swift` 里多处重复“根据 pinned/anchored/scroll 求 rect + fill/stroke”的模板代码。
- **修改后**：组件提供 `rectForRecordIndex / rectsForRecordIndices / fillOverlayRects / strokeDashedSegments / circleDragSegments / circleDragHighlightIndices`。

```77:200:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
static func rectForRecordIndex(...) -> CGRect { /* pinnedTop/pinnedBottom/anchored/scroll 统一分支 */ }
static func fillOverlayRects(context: CGContext, rects: [CGRect], color: CGColor) { /* ... */ }
static func strokeDashedSegments(context: CGContext, segments: [(from: CGPoint, to: CGPoint)], strokeColor: CGColor, lineWidth: CGFloat, dash: [CGFloat]) { /* ... */ }
static func circleDragSegments(...) -> [(from: CGPoint, to: CGPoint)] { /* ... */ }
static func circleDragHighlightIndices(...) -> Set<Int> { /* ... */ }
```

## EventList.swift（iOS）集成点
- **修改后**：iOS `draw` 的 world 部分收敛为“调用 world 组件 + 少量 glue closure”，并把 pinned/overlay/连线串起来。

```2901:3024:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
// draw world: 1) drawVisibleItems 2) drawPinnedOverlays 3) dashed segments + overlays
let stat = EventListCanvasWorldList.drawVisibleItems(...)
EventListCanvasWorldList.drawPinnedOverlays(...)
EventListCanvasWorldList.strokeDashedSegments(...)
EventListCanvasWorldList.fillOverlayRects(...)
```

## EventList.swift（macOS）对齐点
- **修改后**：macOS 端补齐 UUID 驱动状态（anchored/pinned/selected/linking/lineState）与命中/交互，并在 world draw 中加入 pinned/overlay/连线绘制，行为与 iOS 对齐。

```3844:3911:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
// macOS anchoredPinnedRect + lineState
private func anchoredPinnedRect(...)
private func createLineState(pointerId: Int, ...)
private func updateLineState(pointerId: Int, ...)
```

```4723:4801:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
// macOS mouse interaction parity: mouseUp/Dragged handle linking + updateLineState
if let state = circleLineStates[0] { /* end hit circleIndexAt(worldPoint:) then write Edge */ }
updateLineState(pointerId: 0, pointScreen: loc)
```

## 本轮连续编译问题与根因修复（如实记录）
- **`Invalid redeclaration of 'listViewportRectScreen()'`**：iOS 段复制粘贴导致重复定义；删除重复函数保留单一实现。
- **`Missing argument for parameter #1 in call`**：字符串插值中误用转义 `\\\"...\\\"` 破坏表达式；改为正常 `"..."`。
- **`Cannot find 'needsDisplay' in scope`**：iOS `UIView` 误用 macOS `needsDisplay`；改用 `setNeedsDisplay()`。
- **`Invalid redeclaration of 'topPinnedBaseYWorld(offset:)'`**：重复定义；删除重复实现保留单一真源。
- **`Cannot convert value of type 'Int' to expected argument type 'UITouch'`**：把 macOS `pointerId:Int` 的 lineState helper 误插入 iOS 作用域导致；删除误插入段并将 macOS helper 放回 `EventListDrawViewMac`。
- **`Call to method ... requires explicit use of 'self'`**：iOS `draw` 内 closure 捕获 `anchoredPinnedRect` 等方法，补齐 `self.` 以符合 Swift 捕获语义要求。


20260129_104330_EventList_ZoomableCanvas_Implementation_And_OverrideFix

## 背景与目标

将 `EventList`（自绘 + 自维护滚动 `contentOffset`）升级为“可缩放图板（zoomable canvas）”：

- **缩放范围**：100% 为当前效果；最小 10%；最大 200%；越界需要弹性回弹
- **协作规则**：缩放进行中不允许滚动
- **滚动语义**：缩放后滚动按“屏幕像素滚动”（输入是屏幕 px；换算到世界坐标时需除以 scale）
- **命中与交互**：缩放后命中区域严格按几何缩放（视觉缩小 = 命中区域也缩小）
- **性能**：缩放中仍需可用（目标 60fps），并保持现有虚拟化/裁剪

本次修改在分支：`feature/eventlist-zoomable-canvas` 上完成，主要改动集中在：

- `Thread_Ver_0/EventMap/EventList.swift`

## 方案实施：从“屏幕坐标列表”升级为“世界坐标画布”

### 1) iOS：引入缩放状态与捏合手势（UIPinchGestureRecognizer）

在 iOS 的 `EventListDrawView` 中新增缩放相关状态，并添加 pinch 手势：

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 功能：iOS 自绘列表升级为可缩放画布（世界坐标系）
// 位置：class EventListDrawView: UIView, UIGestureRecognizerDelegate

// 关键状态：缩放比例、水平偏移（用于锚点保持）、缩放中禁滚动
fileprivate private(set) var zoomScale: CGFloat = 1.0   // 1.0=100%
private let minZoomScale: CGFloat = 0.10
private let maxZoomScale: CGFloat = 2.00
fileprivate private(set) var isPinching: Bool = false
private var contentOffsetX: CGFloat = 0

// 手势入口：以手势中心为锚点更新缩放（超界橡皮筋，结束时回弹）
@objc private func handlePinch(_ r: UIPinchGestureRecognizer) {
    let anchor = r.location(in: self)
    switch r.state {
    case .began:
        // 缩放开始：停止惯性，清空滚动 touch responders，保证“缩放时不允许滚动”
        stopDeceleration()
        stopZoomAnimation()
        isPinching = true
        pinchAnchorScreen = anchor
        pinchAnchorWorld = screenToWorld(anchor)
        touchResponders.removeAll()
        latestTouchPositions.removeAll()
    case .changed:
        // raw -> rubber band -> setZoomScaleKeepingAnchor(…)
        let raw = pinchStartScale * r.scale
        let rubber = rubberBandScale(raw)
        setZoomScaleKeepingAnchor(rubber, anchorScreen: pinchAnchorScreen, anchorWorld: pinchAnchorWorld)
    case .ended, .cancelled, .failed:
        // 缩放结束：回弹到 [min,max]
        isPinching = false
        startZoomBounceIfNeeded(anchorScreen: anchor)
    default:
        break
    }
}
```

### 2) iOS：滚动从“直接改 offset”变为“屏幕像素滚动 → 世界位移”

修改 `ScrollResponder.handleMove`，把屏幕输入 `deltaY`（像素/点）换算到世界坐标位移：

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 功能：滚动语义改为“屏幕像素滚动”，缩放后保持滚动手感一致
// 函数：ScrollResponder.handleMove(touch:in:)

// 修改前（问题）：缩放后滚动仍按屏幕位移直接加到世界 offset，导致速度/距离语义不一致
// scrollView.contentOffset -= deltaY * scrollView.scrollMultiplier

// 修改后：deltaWorld = deltaScreen / zoomScale
scrollView.contentOffset -= (deltaY * scrollView.scrollMultiplier) / scrollView.zoomScale
```

同时在缩放进行中直接禁用滚动（但同步 lastY 避免抬手跳变）：

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 函数：ScrollResponder.handleMove(touch:in:)

if scrollView.isPinching {
    synchronizePosition(with: touch, in: view)
    return
}
```

### 3) iOS：绘制与虚拟化升级为“世界窗口”，并用 CTM 统一缩放/平移

核心思想：所有绘制几何（行 rect、圆圈、文本、连线）使用“世界坐标（scale=1 的原尺寸）”，然后在 `draw(_:)` 中用 `CGContext` 的 CTM 做变换：

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 功能：进入世界坐标绘制，保证“整体缩放”（不是只缩字）
// 函数：EventListDrawView.draw(_:)

let topWorld = contentOffset
let bottomWorld = contentOffset + viewportWorldSize().height

context.saveGState()
context.scaleBy(x: zoomScale, y: zoomScale)
context.translateBy(x: -contentOffsetX, y: -contentOffset)

// itemRect 在世界坐标下计算（不再减 contentOffset）
let itemMinY = drawingBounds.minY + displayBaseMinY[displayIndex]
// 虚拟化判定也改为 world window：topWorld～bottomWorld
guard itemRect.maxY >= topWorld && itemRect.minY <= bottomWorld else { continue }
```

配套修改：

- `contentRectForRecordIndex(...)`：改为返回世界坐标下的自然 rect（不再 `- offset`）
- `calculateVisibleIndices()`：可见范围判断改为世界窗口
- `updateAnchorPinning(...)` 与 `anchoredPinnedRect*`：将顶部/底部阈值改为 `contentOffset + edgePadding (+ stackHeight)` 的世界坐标语义

### 4) iOS：命中与交互严格几何缩放（screen → world 再算）

所有命中点（绿/红/橙/蓝圈、行命中、连线高亮）统一先做 `screenToWorld`，再用世界几何判断，确保“缩小后更难点到”：

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 功能：严格几何命中（视觉缩小 = 命中区域缩小）
// 函数：checkCircleTap(at:)

let worldPoint = screenToWorld(point)
let contentY = worldPoint.y - drawingBounds.minY
// ...用 worldPoint 与 world rect/circle 计算 dx,dy ...
```

另外为了避免“连线触点坐标在缩放后错位”，连线状态中存储的 `touchPoint` 也改为世界坐标。

## macOS：magnify 缩放 + 禁滚动 + 屏幕像素滚动换算

### 1) magnify(with:) 作为捏合入口

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 功能：macOS 触控板捏合缩放（世界坐标）
// 函数：EventListDrawViewMac.magnify(with:)

override func magnify(with event: NSEvent) {
    let anchor = convert(event.locationInWindow, from: nil)
    let anchorWorld = screenToWorld(anchor)

    switch event.phase {
    case .began:
        isMagnifying = true
        stopZoomTimer()
    case .ended, .cancelled:
        isMagnifying = false
    default:
        break
    }

    let raw = zoomScale * (1 + event.magnification) // magnification 是增量
    let rubber = rubberBandScale(raw)
    setZoomScaleKeepingAnchor(rubber, anchorScreen: anchor, anchorWorld: anchorWorld)

    if event.phase == .ended || event.phase == .cancelled {
        startZoomBounceIfNeeded(anchorScreen: anchor)
    }
}
```

### 2) 缩放中禁滚动 + 滚动换算

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 功能：缩放中禁滚动（规则：缩放时不允许同时滚动）
// 函数：EventListDrawViewMac.scrollWheel(with:)

if isMagnifying { return }
```

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 功能：屏幕像素滚动 → 世界位移（缩放后手感一致）
// 函数：EventListDrawViewMac.scrollWheel(with:)

contentOffset -= (event.deltaY * scrollMultiplier) / max(zoomScale, 0.0001)
```

并将 macOS 的绘制同样切换为世界坐标 CTM（scale + translate）以保证整体缩放。

## 编译错误修复记录：缺少 override

### 报错

文件：`Thread_Ver_0/EventMap/EventList.swift`  
报错：`Overriding declaration requires an 'override' keyword`  
位置：`EventListDrawView` 内的 `gestureRecognizerShouldBegin`

### 修复前（编译失败）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 函数：gestureRecognizerShouldBegin(_:)
// 问题：编译器认为这是重写基类/已存在声明的方法，但缺少 override

func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    // ...
    return true
}
```

### 修复后（编译通过）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 函数：gestureRecognizerShouldBegin(_:)
// 修复：补齐 override 关键字

override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    // ...
    return true
}
```

## 变更总结（如实）

- **新增**：iOS/macOS 的缩放状态、橡皮筋与回弹逻辑（iOS 使用 `CADisplayLink`，macOS 使用 `Timer`）
- **改造**：滚动从“直接更新 offset”升级为“屏幕像素滚动 → 世界位移（除以 scale）”
- **改造**：绘制入口改为世界坐标统一缩放/平移（CTM），虚拟化窗口改为 world window
- **改造**：命中/连线触点统一走 `screenToWorld`，严格几何缩放
- **修复**：补齐 `gestureRecognizerShouldBegin` 的 `override` 关键字，解决编译错误


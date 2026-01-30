20260130_095724

## 目标

把“缩放百分比显示 + 复位按钮”从 `RecordList` 的 SwiftUI overlay，改为 `EventList` 原生自绘 HUD，并按 **方案A** 支持：

- HUD 使用**屏幕坐标**（不随 `zoomScale` 缩放，也不随 `contentOffset` 滚动）
- 当顶部存在“冻结/堆叠 pinned 卡片”时，HUD 自动下移**避开顶部冻结区**，避免遮挡与误触
- 点击复位仍走现有 `EventListCamera` 单一真源链路（通过 `onCameraChanged` 回写到 `@AppStorage`）

## 修改前（Before）

### SwiftUI HUD 位于 `RecordList` 的右上角 overlay

问题：

- HUD 不是 `EventList` 自绘的一部分，视觉/交互不在同一套“画布系统”里。
- 当顶部存在 pinned/冻结卡片时，HUD 的位置无法按 pinned 区域自动避让（需要额外 SwiftUI 布局协作）。

```swift
// File: Thread_Ver_0/RecordList.swift
// Before: SwiftUI overlay HUD (百分比 + 复位按钮)
// 位置：ZStack(alignment: .topTrailing)
HStack(spacing: 10) {
    Text("\(Int((storedCameraScale * 100).rounded()))%")
        .font(.caption)
        .monospacedDigit()
        .foregroundColor(.secondary)

    Button("复位") {
        storedCameraScale = 1.0
        storedCameraOffsetX = 0.0
        storedCameraOffsetY = 0.0
    }
    .font(.caption)
    .buttonStyle(.bordered)
    .controlSize(.small)
}
.padding(.trailing, 12)
.padding(.top, 8)
```

## 修改后（After）

### 1) 移除 `RecordList` 的 SwiftUI HUD overlay（避免与自绘重复）

```swift
// File: Thread_Ver_0/RecordList.swift
// After: 移除 SwiftUI HUD，HUD 由 EventList 原生自绘提供
// ZStack 中只保留 EventList(...)
```

### 2) iOS：在 `EventListDrawView` 内自绘 HUD，并按方案A避开顶部冻结区

实现要点：

- 在 `draw(_:)` 中：完成世界坐标绘制后 `restoreGState()` 回到屏幕坐标，再绘制 HUD（不随缩放/滚动）
- HUD 顶部 y：`max(safeAreaTop + margin, topFrozenScreenBottomY() + margin)`（方案A避让）
- `touchesBegan` 最前置 HUD hit-test：命中“复位”按钮则复位并吞掉触摸，避免误触圆点/滚动

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// iOS: class EventListDrawView
// After: HUD 自绘 + 方案A（避开顶部冻结区）

private struct HudLayout { var percentRect: CGRect = .zero; var resetRect: CGRect = .zero }
private var lastHudLayout: HudLayout = .init()

private func topFrozenScreenBottomY() -> CGFloat {
    // pinnedTopIndices + anchoredEdge==.top（且不在 pinnedTop/pinnedBottom 中） -> 冻结行数
    // pinned 的 y 在屏幕坐标下与 contentOffset 无关，可用 itemHeight/spacing/zoomScale 推导
    // 返回：顶部冻结区底边（屏幕坐标）
    // ...
}

private func drawHUDScreenSpace(context: CGContext) {
    // 屏幕坐标绘制“xx%”与自绘“复位”按钮
    // topY = max(safeAreaTop+8, topFrozenScreenBottomY()+8)
    // 缓存 lastHudLayout.resetRect 用于命中
    // ...
}

override func draw(_ rect: CGRect) {
    // ... world transform 绘制内容 ...
    context.restoreGState() // 退出世界坐标
    drawHUDScreenSpace(context: context) // 屏幕坐标 HUD（方案A避让）
    context.restoreGState() // 结束裁剪
}

override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    // HUD 命中优先：命中 resetRect 则 setCameraFromExternal(.default) 并吞掉触摸
    // 然后才进入圆点/卡片/滚动的既有命中逻辑
    // ...
}
```

### 3) macOS：在 `EventListDrawViewMac` 内自绘 HUD，并优先命中复位

实现要点：

- 在 `draw(_:)` 中：退出世界坐标变换后绘制 HUD（屏幕坐标）
- 在 `mouseDown` 最前置 HUD hit-test：命中“复位”按钮则复位并 `return`

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// macOS: class EventListDrawViewMac
// After: HUD 自绘 + reset 命中优先

private struct HudLayout { var percentRect: CGRect = .zero; var resetRect: CGRect = .zero }
private var lastHudLayout: HudLayout = .init()

private func drawHUDScreenSpace(context: CGContext) {
    // 屏幕坐标绘制“xx%” + 自绘“复位”按钮，并缓存 resetRect
    // ...
}

override func mouseDown(with event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    if lastHudLayout.resetRect.contains(p) {
        setCameraFromExternal(.default, animated: false)
        return
    }
    // ...原有圆点命中...
}

override func draw(_ dirtyRect: NSRect) {
    // ... world transform 绘制内容 ...
    context.restoreGState() // 退出世界坐标
    drawHUDScreenSpace(context: context) // 屏幕坐标 HUD
    context.restoreGState() // 结束裁剪
}
```

## 行为变化总结

- **Before**：HUD/复位由 SwiftUI overlay 提供；与 `EventList` 自绘渲染链路分离；对 pinned 顶部冻结区不具备天然避让能力。
- **After**：HUD/复位由 `EventList` 原生自绘提供；HUD 使用屏幕坐标；iOS 端按方案A自动避开顶部冻结区；复位命中优先，避免与圆点/滚动交互冲突。


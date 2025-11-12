# EventList: Top-stack dynamic boundary gap (red selection floats)

- Timestamp: 2025-11-12 17:07:59
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView`)

## Observation
- 场景：A 行（接近顶部）已被红圈选中并堆叠悬浮；随后 B 行（接近底部）也被红圈选中。
- 持续向上滚动，使两行都向上移动：
  - A 行越过屏幕上边界后正常贴顶悬浮；
  - B 行越过 A 的下边缘但仍在屏幕内时，仍随列表移动而未悬浮；
  - 只有当 B 完全越过屏幕上边界（离开可见区域）时，才瞬间出现在 A 下方。

## Root Cause
- 顶部堆叠的候选判定仍使用静态阈值 `drawingBounds.minY + edgePadding`，没有考虑已有堆叠行占据的高度；因此 B 在超越 A 的底边之后未立即加入堆叠，而要等到整行离开屏幕（`itemMaxY < staticTopEdge`）。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: computePinnedTopCandidates()
// Issue: Uses a fixed top edge when deciding red-selection top-stack membership,
//        so rows crossing only the dynamic stack boundary are not pinned immediately.
private func computePinnedTopCandidates() -> [Int] {
    ...
    let topY = drawingBounds.minY + edgePadding
    ...
    if itemMaxY < topY {
        candidates.append((idx: idx, minY: itemMinY))
    }
    ...
}
```

- 与此对比，绿圈单锚的 `updateAnchorPinning` 已改用“动态上边界”（堆叠底边），两者判定不一致导致“越过 A 下边界但未越过屏幕上沿”的过渡期仍算列表内部，从而出现“先消失再悬浮”。

## Next Step
- 将顶部堆叠的触发阈值改为动态边界（例如基于 `anchoredPinnedRect(in: stackOffset: pinnedTopIndices.count)`），使红圈悬浮与绿圈锚定使用同一基准。这样 B 一旦越过堆叠底边就能立即进入顶部堆叠，避免可见闪动。*** End Patch


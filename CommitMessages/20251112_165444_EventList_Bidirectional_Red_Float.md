# EventList: Bidirectional floating for red-selected stacks and dynamic anchor bounds

- Timestamp: 2025-11-12 16:54:44
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView`)

## Requirement
- 红圈悬浮需与绿圈单锚行为一致：
  - 越过上边界时贴靠顶部；
  - 越过下边界时贴靠底部；
  - 多条被选中行在顶部/底部按抵达顺序堆叠，后到者紧邻先到者。
- 绿圈悬浮需避让红圈堆叠，保持不重叠。

## Summary
- 新增 `pinnedBottomIndices` 追踪“底部堆叠”队列，滚动和锚定更新时同步维护顶部/底部候选。
- 为 `updateAnchorPinning` 引入动态上下边界，考虑顶部/底部堆叠后再决定绿圈单锚贴边。
- 命中检测、绘制与高亮逻辑扩展为支持顶部与底部两套堆叠几何。

## Key Code

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: updateAnchorPinning(oldOffset:newOffset:)
// Purpose: Recompute anchoring using dynamic top/bottom edges so green single-anchor
//          floats share space with red top/bottom stacks without overlap.
fileprivate func updateAnchorPinning(oldOffset: CGFloat, newOffset: CGFloat) {
    ...
    let topEdge: CGFloat = {
        if !pinnedTopIndices.isEmpty {
            let underTopStackRect = anchoredPinnedRect(in: drawingBounds, stackOffset: pinnedTopIndices.count)
            return underTopStackRect.minY
        } else {
            return drawingBounds.minY + edgePadding
        }
    }()
    let bottomEdge: CGFloat = {
        if !pinnedBottomIndices.isEmpty {
            let aboveBottomStackRect = anchoredPinnedRectBottom(in: drawingBounds, stackOffset: pinnedBottomIndices.count)
            return aboveBottomStackRect.maxY
        } else {
            return drawingBounds.maxY - edgePadding
        }
    }()
    if itemMinY < topEdge {
        anchoredEdge = .top
    } else if itemMaxY > bottomEdge {
        anchoredEdge = .bottom
    } else {
        anchoredEdge = .none
    }
    setNeedsDisplay()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: computePinnedBottomCandidates()
// Purpose: Maintain bottom-stack order for red-selected rows that leave the viewport
//          so later arrivals line up above earlier ones at the bottom edge.
private func computePinnedBottomCandidates() -> [Int] {
    guard !selectedIndices.isEmpty else { return [] }
    let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: customHeight ?? bounds.height)
    let bottomY = drawingBounds.maxY - edgePadding

    var candidates: [(idx: Int, minY: CGFloat)] = []
    for idx in selectedIndices {
        let reversedIndex = records.count - 1 - idx
        let itemMinY = drawingBounds.minY + edgePadding - contentOffset
            + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
        let itemMaxY = itemMinY + EventEntity.itemHeight
        if itemMaxY > bottomY {
            candidates.append((idx: idx, minY: itemMinY))
        }
    }
    if candidates.isEmpty { return [] }

    let candidateSet = Set(candidates.map { $0.idx })
    var ordered: [Int] = pinnedBottomIndices.filter { candidateSet.contains($0) }
    let existingSet = Set(ordered)

    let appended = candidates
        .filter { !existingSet.contains($0.idx) }
        .sorted { $0.minY > $1.minY } // nearer to bottom first
        .map { $0.idx }
    ordered.append(contentsOf: appended)
    return ordered
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: draw(_ rect:)
// Purpose: Render top and new bottom stacks (red selection floats) before drawing
//          the single green anchor so both sides respect arrival order and avoid overlap.
if !pinnedTopIndices.isEmpty {
    for (stackIdx, idx) in pinnedTopIndices.enumerated() {
        ...
        let pinnedRect = anchoredPinnedRect(in: drawingBounds, stackOffset: stackIdx)
        EventEntity.draw(record: records[idx], in: pinnedRect, context: context)
        ...
    }
}
if !pinnedBottomIndices.isEmpty {
    for (stackIdx, idx) in pinnedBottomIndices.enumerated() {
        let pinnedRect = anchoredPinnedRectBottom(in: drawingBounds, stackOffset: stackIdx)
        EventEntity.draw(record: records[idx], in: pinnedRect, context: context)
        ...
    }
}
if let aIndex = anchoredIndex,
   anchoredEdge != .none,
   !pinnedTopIndices.contains(aIndex),
   !pinnedBottomIndices.contains(aIndex) {
    let pinnedRect = anchoredPinnedRect(in: drawingBounds)
    EventEntity.draw(record: records[aIndex], in: pinnedRect, context: context)
    ...
}
```

## Behavior
- 多条红圈选中行可同时悬浮于顶部或底部，秉持先到先贴、后到挨靠的规则。
- 绿圈单锚在任一方向贴边时，会自动让位于对应堆叠槽位，避免遮挡。
- 命中检测与高亮（浅红/蓝/黄）均使用相同的顶部/底部几何，点击与视觉反馈保持一致。



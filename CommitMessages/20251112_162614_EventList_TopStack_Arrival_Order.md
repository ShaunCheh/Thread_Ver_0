# EventList: Top stack “arrival-order” pinning (先到先贴边，后到紧邻)

- Timestamp: 2025-11-12 16:26:14
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView`)

## Requirement
- 当多条被红圈选中的行滚动至离开可见区域（上/下）时：
  - **先抵达**某侧屏幕边框（即先离开可见区域）的行，贴着该侧边框显示；
  - **后抵达**该侧边框的行，**紧邻**先抵达者之下显示（对于顶部为下方、iOS 坐标 y 向下递增）。
- 目标：顶部“堆叠悬浮”的顺序不再是索引排序，而是“抵达顺序”，保证视觉与交互符合直觉的先后关系。

## Summary of Changes
- 替换顶部堆叠集合的排序逻辑：
  - 保持现有已堆叠项的相对顺序（稳定性）；
  - 新进入堆叠的条目根据内容坐标的 `minY`（越小越先到顶部）升序追加，形成“到达顺序”。
- 与之前已实现的“绿圈单锚使用动态上边界（避让顶部堆叠）”配合，避免绿圈悬浮与红圈堆叠重叠。

## Key Code

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Func: computePinnedTopCandidates()
// Purpose: Build the top stack using an arrival-order rule:
//  - Keep existing pinned items' relative order stable.
//  - Append newly out-of-viewport selected items by ascending content-space minY
//    (earlier arrival → smaller minY → placed closer to the top boundary).
private func computePinnedTopCandidates() -> [Int] {
    guard !selectedIndices.isEmpty else { return [] }
    let drawingHeight = customHeight ?? bounds.height
    let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: drawingHeight)
    let topY = drawingBounds.minY + edgePadding
    let bottomY = drawingBounds.maxY - edgePadding
    
    // Collect candidates with their content minY for arrival ordering
    var candidates: [(idx: Int, minY: CGFloat)] = []
    candidates.reserveCapacity(selectedIndices.count)
    for idx in selectedIndices {
        let reversedIndex = records.count - 1 - idx
        let itemMinY = drawingBounds.minY + edgePadding - contentOffset
            + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
        let itemMaxY = itemMinY + EventEntity.itemHeight
        // Out of visible area (above top or below bottom) → should float in top stack
        if itemMaxY < topY || itemMinY > bottomY {
            candidates.append((idx: idx, minY: itemMinY))
        }
    }
    if candidates.isEmpty { return [] }
    
    // Keep existing pinned items that are still candidates (stable relative order)
    let candidateSet = Set(candidates.map { $0.idx })
    var ordered: [Int] = pinnedTopIndices.filter { candidateSet.contains($0) }
    let existingSet = Set(ordered)
    
    // Newly entering items: append by ascending minY (earlier arrival first)
    let appended = candidates
        .filter { !existingSet.contains($0.idx) }
        .sorted { $0.minY < $1.minY }
        .map { $0.idx }
    ordered.append(contentsOf: appended)
    return ordered
}
```

## Behavior
- 顶部堆叠将按“抵达顺序”自上而下排列：先到的更靠近屏幕顶边；后到的依次排在其下方。
- 已经在堆叠中的项目在仍满足堆叠条件时，保持相对顺序不变；返回可见区域后会自然移出堆叠。
- 与绿圈单锚的“动态上边界”兼容：当顶部已有堆叠，绿圈单锚会固定在堆叠之后的下一槽位，避免重叠。

## Notes
- 当前规则应用于“顶部堆叠”；若未来需要“底部堆叠”，可对称引入 `pinnedBottomIndices` 与相应动态边界判定。
- 命中检测与高亮覆盖会自动沿用堆叠几何（依赖统一的 `anchoredPinnedRect` 方法族）。



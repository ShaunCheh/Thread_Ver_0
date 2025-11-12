# EventList: Dynamic thresholds for top/bottom red stacks

- Timestamp: 2025-11-12 17:17:02
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView`)

## Summary
- 问题：顶部/底部堆叠仍使用固定边界，导致新选中的红圈行必须完全离开可见区域才会悬浮，出现“闪现”。
- 解决：为顶部与底部堆叠计算动态阈值，基于堆叠槽位高度判断是否越界；只要行的自然位置越过堆叠边缘，即刻加入堆叠，实现“越过即贴边”。

## Key Changes

### 1) 顶部堆叠改用动态阈值
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: computePinnedTopCandidates()
// Purpose: Use accumulated stack height as dynamic threshold so a row entering
//          above the existing stack immediately floats below it.
private func computePinnedTopCandidates() -> [Int] {
    ...
    let topY = drawingBounds.minY + edgePadding
    let stride = EventEntity.itemHeight + EventEntity.itemSpacing

    let candidates: [(idx: Int, minY: CGFloat)] = selectedIndices.compactMap { idx in
        ...
        let itemMinY = drawingBounds.minY + edgePadding - contentOffset
            + CGFloat(reversedIndex) * stride
        return (idx: idx, minY: itemMinY)
    }.sorted { lhs, rhs in
        if lhs.minY == rhs.minY { return lhs.idx < rhs.idx }
        return lhs.minY < rhs.minY
    }

    var result: [Int] = []
    for candidate in candidates {
        let dynamicThreshold = topY + CGFloat(result.count) * stride
        if candidate.minY <= dynamicThreshold {
            result.append(candidate.idx)
        }
    }
    return result
}
```

### 2) 底部堆叠同样使用动态阈值
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: computePinnedBottomCandidates()
// Purpose: Mirror the top-stack logic so rows crossing the bottom stack boundary
//          immediately float, maintaining symmetric behaviour.
private func computePinnedBottomCandidates() -> [Int] {
    ...
    let bottomY = drawingBounds.maxY - edgePadding
    let stride = EventEntity.itemHeight + EventEntity.itemSpacing

    let candidates: [(idx: Int, maxY: CGFloat)] = selectedIndices.compactMap { idx in
        ...
        let itemMinY = drawingBounds.minY + edgePadding - contentOffset
            + CGFloat(reversedIndex) * stride
        let itemMaxY = itemMinY + EventEntity.itemHeight
        return (idx: idx, maxY: itemMaxY)
    }.sorted { lhs, rhs in
        if lhs.maxY == rhs.maxY { return lhs.idx > rhs.idx }
        return lhs.maxY > rhs.maxY
    }

    var result: [Int] = []
    for candidate in candidates {
        let dynamicThreshold = bottomY - CGFloat(result.count) * stride
        if candidate.maxY >= dynamicThreshold {
            result.append(candidate.idx)
        }
    }
    return result
}
```

## Behaviour
- 红圈在顶部或底部悬浮时，与绿圈锚定共享同样的“越过即贴边”体验，不再发生“先消失再浮现”。
- 维持多选抵达顺序：顶部按从上到下，底部按从下到上堆叠；动态阈值自动考虑已有堆叠高度。
- 与既有的高亮、命中、连线逻辑兼容（统一使用堆叠矩形）。



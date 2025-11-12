# EventList: Dynamic top boundary for green-anchor floating to avoid overlap with red top stack

- Timestamp: 2025-11-12 15:53:44
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView`)

## Summary
- Problem: When a red-selected row floats at the top via the top stack, a green-anchor row (linking source) could also float at the top and visually overlap it.
- Change: Introduce a dynamic “top visible boundary” when computing the green single-anchor pinning. If there are already red-selected rows stacked at the top (`pinnedTopIndices`), the green-anchor’s top pin uses the first slot under the stack, ensuring non-overlapping positions.
- Result: Red stack at the top remains, green anchor floats immediately below the stacked rows; content continues scrolling underneath.

## Key Changes

### 1) Dynamic top boundary in pinning decision
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: updateAnchorPinning(oldOffset:newOffset:)
// Purpose: Use a dynamic top boundary under the red top stack so that the
//          green single-anchor (.top) does not overlap with stacked red selections.
fileprivate func updateAnchorPinning(oldOffset: CGFloat, newOffset: CGFloat) {
    guard let aIndex = anchoredIndex else {
        anchoredEdge = .none
        return
    }

    let drawingHeight = customHeight ?? bounds.height
    let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: drawingHeight)

    // Position in content coordinates at the new offset
    let reversedIndex = records.count - 1 - aIndex
    let itemMinY = drawingBounds.minY + edgePadding - newOffset
        + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
    let itemMaxY = itemMinY + EventEntity.itemHeight

    // Dynamic top boundary: if top stack exists, use the first slot under the stack;
    // otherwise fall back to the original inner top padding edge.
    let baseTopEdge = drawingBounds.minY + edgePadding
    let topEdge: CGFloat = {
        if !pinnedTopIndices.isEmpty {
            let underTopStackRect = anchoredPinnedRect(in: drawingBounds, stackOffset: pinnedTopIndices.count)
            return underTopStackRect.minY
        } else {
            return baseTopEdge
        }
    }()

    // Pin to top/bottom if crossing dynamic edges; otherwise, no pin
    if itemMinY < topEdge {
        anchoredEdge = .top
    } else if itemMaxY > drawingBounds.maxY - edgePadding {
        anchoredEdge = .bottom
    } else {
        anchoredEdge = .none
    }

    setNeedsDisplay()
}
```

### 2) Top-anchored rect placed beneath the red top stack
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: anchoredPinnedRect(in:)
// Purpose: When anchoring to .top and a red top stack exists, place the
//          green single-anchor in the next slot after the stack to avoid overlap.
private func anchoredPinnedRect(in drawingBounds: CGRect) -> CGRect {
    let pinnedMinY: CGFloat
    switch anchoredEdge {
    case .top:
        if !pinnedTopIndices.isEmpty {
            pinnedMinY = anchoredPinnedRect(in: drawingBounds, stackOffset: pinnedTopIndices.count).minY
        } else {
            pinnedMinY = drawingBounds.minY + edgePadding
        }
    case .bottom:
        pinnedMinY = drawingBounds.maxY - edgePadding - EventEntity.itemHeight
    case .none:
        pinnedMinY = drawingBounds.minY + edgePadding
    }
    return CGRect(
        x: drawingBounds.minX + 12,
        y: pinnedMinY,
        width: drawingBounds.width - 24,
        height: EventEntity.itemHeight
    )
}
```

## Behavior
- If rows 4, 5 are red-selected and stacked at top, and row 10 becomes the green-anchor:
  - Row 10 pins to the first slot immediately below the red stack (without overlapping row 4/5).
  - The list continues to scroll; visible content area effectively uses the stacked rows’ bottom as the top boundary for pinning decisions.

## Notes
- Bottom-edge logic is unchanged.
- Hit-testing and line drawing adapt automatically since they use the same `anchoredPinnedRect` geometry helpers.



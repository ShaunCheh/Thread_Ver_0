# Circle Drag Row Highlight (iOS EventList)

- Timestamp: 2025-11-11 18:08:25
- Purpose: When dragging from a green circle to create a connection, visually highlight any other row the finger enters with a light red overlay.
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView` only)

## Summary
Added hit-testing for touch positions during green-circle dragging. Any row (except the source row) currently under a circle-drag touch gets a semi-transparent red overlay to provide immediate visual feedback for potential linking.

## Key Additions

### 1) Row hit-testing helper
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: indexAt(point:)
// Feature: Convert a touch point to its corresponding record row index (accounting for reversed order and scrolling).
private func indexAt(point: CGPoint) -> Int? {
    let drawingWidth = customWidth ?? bounds.width
    let drawingHeight = customHeight ?? bounds.height
    let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: drawingHeight)

    var yOffset: CGFloat = edgePadding - contentOffset
    for (reversedIndex, _) in records.reversed().enumerated() {
        let itemRect = CGRect(
            x: drawingBounds.minX + 12,
            y: drawingBounds.minY + yOffset,
            width: drawingBounds.width - 24,
            height: EventEntity.itemHeight
        )
        if itemRect.contains(point) {
            return records.count - 1 - reversedIndex // 转回原始索引
        }
        yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
        if itemRect.minY > drawingBounds.maxY { break }
    }
    return nil
}
```

### 2) Highlight overlay during drawing
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: draw(_:)
// Feature: After drawing entities and connection lines, overlay light red fill on rows under active drag touches.
// Overlay respects anchored (pinned) row position.

// 高亮：当拖拽圆圈的触点进入其他行时，用浅红色覆盖该行
if !circleLineStates.isEmpty {
    var highlightIndices = Set<Int>()
    for state in circleLineStates.values {
        if let idx = indexAt(point: state.touchPoint), idx >= 0, idx < records.count, idx != state.circleIndex {
            highlightIndices.insert(idx)
        }
    }
    if !highlightIndices.isEmpty {
        context.saveGState()
        let overlayColor = UIColor.systemRed.withAlphaComponent(0.15).cgColor
        for idx in highlightIndices {
            let rectToHighlight: CGRect
            if let aIndex = anchoredIndex, aIndex == idx, anchoredEdge != .none {
                rectToHighlight = anchoredPinnedRect(in: drawingBounds)
            } else {
                let reversedIndex = records.count - 1 - idx
                let y = drawingBounds.minY + edgePadding - contentOffset + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
                rectToHighlight = CGRect(
                    x: drawingBounds.minX + 12,
                    y: y,
                    width: drawingBounds.width - 24,
                    height: EventEntity.itemHeight
                )
            }
            context.setFillColor(overlayColor)
            context.fill(rectToHighlight)
        }
        context.restoreGState()
    }
}
```

## Behavior
| Action | Result |
|--------|--------|
| Start drag from a green circle | Source row remains normal; connection line draws. |
| Drag finger over another row | That row gets a light red overlay (alpha ≈ 0.15). |
| Drag across multiple rows | All entered rows (except source) highlight simultaneously. |
| Row pinned (anchored) at top/bottom | Overlay uses pinned rect to align with fixed row position. |
| Lift finger (touch end) | Highlights disappear next redraw (no active circleLineStates). |

## Implementation Notes
- Overlay drawn after entities and connection dashed lines to ensure visibility.
- Uses Set<Int> to avoid duplicate fills when multiple touches enter the same row.
- Reuses existing `anchoredPinnedRect` logic to correctly position pinned row highlight.
- Touch movement already triggers `setNeedsDisplay()` via `updateLineState`, ensuring responsive highlights.

## Test Steps
1. Begin touch on a green circle (row A). Confirm standard behavior (line starts).
2. Drag into row B: observe light red overlay on row B.
3. Continue into row C: row B + C are both highlighted.
4. Release touch: all overlays vanish.
5. Pin a row (scroll so a row becomes anchored) then drag into it: highlight aligns with pinned position.

## Potential Enhancements
- Distinguish "hover target" (last entered row) with a stronger color than secondary targets.
- Add haptic feedback when first entering a new row.
- Provide callback to higher-level logic for semantic linking suggestions.

## Scope Limitation
- macOS `EventListDrawViewMac` not yet updated; identical logic can be ported if needed.

## Next Possible Step
If you want macOS parity, implement a similar indexAt + overlay block in the Mac draw method and adapt to 6px circle radius.

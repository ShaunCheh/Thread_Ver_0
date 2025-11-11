# EventList iOS: Red Mode Blue Highlight (Source Row)

- Timestamp: 2025-11-11 18:45:03
- Purpose: In red-circle link mode, apply the light blue highlight to the source row itself (the row that entered red link mode), instead of highlighting rows under touches.
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView`)

## Summary
Refined the red link mode highlight logic: when a user taps the red circle to enter link mode on a row, that row is now highlighted in light blue. The highlight follows anchoring (top/bottom pin) just like the green-circle logic. No connection line is drawn in red mode.

## Key Change

### Blue highlight of the source row in red link mode
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
// Purpose: When red link mode is active, fill the source row's rect with a light blue overlay.
// 高亮B：红圈连线模式下，源行用浅蓝色覆盖（不画线）
if let source = redLinkSourceIndex, source >= 0, source < records.count {
    context.saveGState()
    let overlayColor = UIColor.systemBlue.withAlphaComponent(0.15).cgColor
    let rectToHighlight: CGRect
    if let aIndex = anchoredIndex, aIndex == source, anchoredEdge != .none {
        rectToHighlight = anchoredPinnedRect(in: drawingBounds)
    } else {
        let reversedIndex = records.count - 1 - source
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
    context.restoreGState()
}
```

## Behavior
- Tap a row’s red circle to enter red link mode: that source row immediately gets a light blue overlay.
- Scroll near edges: if the source row is anchored, the highlight pins with it at the top/bottom, reusing `anchoredPinnedRect`.
- No lines are drawn in red mode; green-circle drag behavior remains unchanged (dashed line + red overlays on entered rows).
- Exiting red link mode (tap the same red circle again) removes the blue highlight.

## Test Steps
1. Tap a row’s red circle → source row turns light blue.
2. Scroll the list so the source row approaches top/bottom edge → observe pinned highlight.
3. Tap the same red circle again → blue highlight disappears.
4. Drag from a green circle while red mode is active → red overlays work as before, and can coexist.

## Notes
- The previous implementation highlighted rows under touches in red mode; this change simplifies UX to highlight only the source row.
- If desired, we can add a subtle outline on the red circle when in red mode for clearer affordance.

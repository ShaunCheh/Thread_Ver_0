# EventList iOS: Haptic Feedback on Circle Entry

- Timestamp: 2025-11-11 18:18:57
- Purpose: While dragging from a green circle to create a connection, provide iOS haptic feedback when the finger enters another row’s green circle area.
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView` only)

## Summary
Introduce haptic feedback during circle-drag interactions. When the drag point enters a different row’s green circle (excluding the source row), trigger a single medium impact haptic. Re-entry after leaving will trigger again. Pinned rows (anchored to top/bottom) are correctly detected.

## Key Changes

### 1) Track last haptic target in per-touch state
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: struct member (inside EventListDrawView)
// Symbol: CircleLineState
// Purpose: Remember which target circle already fired haptics to avoid repeated triggers while staying inside it.
private struct CircleLineState {
    let circleIndex: Int
    var touchPoint: CGPoint
    // 最近一次触发触感反馈的目标圆圈索引（防止在同一目标内重复触发）
    var lastHapticTargetIndex: Int? = nil
}
```

### 2) Initialize state with haptics tracker
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: createLineState(for:circleIndex:point:)
// Purpose: Initialize per-touch circle drag state including the lastHapticTargetIndex tracker.
private func createLineState(for touch: UITouch, circleIndex: Int, point: CGPoint) {
    circleLineStates[touch] = CircleLineState(circleIndex: circleIndex, touchPoint: point, lastHapticTargetIndex: nil)
    setNeedsDisplay()
}
```

### 3) Detect entry into target circle and trigger haptics
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateLineState(for:point:)
// Purpose: On drag move, detect circle entry and trigger haptic once per target; reset when leaving all circles.
private func updateLineState(for touch: UITouch, point: CGPoint) {
    guard var state = circleLineStates[touch] else { return }
    state.touchPoint = point

    // 检测是否进入了某一行的绿色圆圈区域（不包含源行）
    if let enteredIndex = circleIndexAt(point: point), enteredIndex != state.circleIndex {
        if state.lastHapticTargetIndex != enteredIndex {
            // 首次进入该目标圆圈，触发触感反馈
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.prepare()
            generator.impactOccurred()
            state.lastHapticTargetIndex = enteredIndex
            Debugger.log("📳 触感反馈：进入圆圈 #\(enteredIndex)")
        }
    } else {
        // 离开所有目标圆圈时，清空记录，便于下次再次进入可触发
        state.lastHapticTargetIndex = nil
    }

    circleLineStates[touch] = state
    setNeedsDisplay()
}
```

### 4) Circle hit-testing (with pinned row support)
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: circleIndexAt(point:)
// Purpose: Determine if a touch point is inside any row’s green circle, respecting anchored (pinned) rows; return original records index.
private func circleIndexAt(point: CGPoint) -> Int? {
    let drawingWidth = customWidth ?? bounds.width
    let drawingHeight = customHeight ?? bounds.height
    let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: drawingHeight)

    let circleRadius: CGFloat = 12

    // 1) Anchored/pinned row has fixed position — test it first
    if let aIndex = anchoredIndex, anchoredEdge != .none {
        let pinnedRect = anchoredPinnedRect(in: drawingBounds)
        let center = CGPoint(x: pinnedRect.maxX - circleRadius - 8, y: pinnedRect.midY)
        let dx = point.x - center.x
        let dy = point.y - center.y
        if (dx*dx + dy*dy) <= circleRadius*circleRadius {
            return aIndex
        }
    }

    // 2) Regular rows follow contentOffset — iterate reversed and map back to original index
    var yOffset: CGFloat = edgePadding - contentOffset
    for (reversedIndex, _) in records.reversed().enumerated() {
        let itemRect = CGRect(
            x: drawingBounds.minX + 12,
            y: drawingBounds.minY + yOffset,
            width: drawingBounds.width - 24,
            height: EventEntity.itemHeight
        )

        let originalIndex = records.count - 1 - reversedIndex
        if let aIndex = anchoredIndex, aIndex == originalIndex, anchoredEdge != .none {
            // This row is pinned; skip here (already tested above)
            yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
            if itemRect.minY > drawingBounds.maxY { break }
            continue
        }

        let center = CGPoint(x: itemRect.maxX - circleRadius - 8, y: itemRect.midY)
        let dx = point.x - center.x
        let dy = point.y - center.y
        if (dx*dx + dy*dy) <= circleRadius*circleRadius {
            return originalIndex
        }

        yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
        if itemRect.minY > drawingBounds.maxY { break }
    }

    return nil
}
```

## Behavior
- Entering another row’s green circle during drag: one medium haptic tap.
- Staying within the same circle: no repeated haptics.
- Leaving all circles and re-entering: haptic triggers again on entry.
- Source row: excluded from triggering haptics.
- Pinned rows: circle hit-testing considers the pinned position for accurate feedback.

## Test Steps
1. Start dragging from a row’s green circle.
2. Move into another row’s green circle: feel one haptic "tap".
3. Keep moving inside that circle: no additional haptics.
4. Move out, then back into the same circle: another single haptic.
5. Scroll to pin a row (top/bottom), then enter its circle while pinned: haptic should trigger on entry.

## Notes
- Uses UIImpactFeedbackGenerator(.medium). Can be tuned to .light or .heavy.
- Multi-touch is supported; each touch tracks its own last haptic target.
- Feedback triggers only on target-circle entry, not on general row entry (that remains visual-only via the red overlay).

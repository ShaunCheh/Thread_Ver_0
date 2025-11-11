# EventList iOS: Red Circle Link Mode (No-Line Linking)

- Timestamp: 2025-11-11 18:37:46
- Purpose: Add a red circle next to the green circle per row. Tapping the red circle puts the row into a "link mode" similar to the green circle drag, but without drawing lines. Rows entered by touch get a light blue overlay. The source row anchors (pins) to edges while scrolling, reusing existing logic.
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView` only)

## Summary
- Draw a red circle left to each green circle.
- Tap red circle to toggle a special link mode:
  - On enter: set the tapped row as anchor (can pin to top/bottom at edges while scrolling).
  - On exit (tap same red circle again): leave link mode (and clear anchor if no other circle drag keeps it).
- While in red link mode: don’t draw connection lines; instead, lightly highlight rows under active touch points in blue, excluding the source row.
- Green circle drag behavior is unchanged (keeps lines + red highlight overlay).

## Key Changes

### 1) State for red link mode and touch tracking
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: properties (inside EventListDrawView)
// Purpose: Track red link mode source row and latest touch positions for blue highlights.
private var redLinkSourceIndex: Int? = nil
private var latestTouchPositions: [UITouch: CGPoint] = [:]
```

### 2) Hit-test for red circle taps
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: checkRedCircleTap(at:)
// Purpose: Detect taps on the red circle (left of the green circle) and return the row index.
private func checkRedCircleTap(at point: CGPoint) -> Int? {
    let drawingWidth = customWidth ?? bounds.width
    let drawingHeight = customHeight ?? bounds.height
    let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: drawingHeight)

    var yOffset: CGFloat = 12 - contentOffset
    let circleRadius: CGFloat = 12  // 红圈半径与绿圈一致
    let spacing: CGFloat = 8        // 红圈与绿圈之间的间距

    for (index, _) in records.reversed().enumerated() {
        let itemRect = CGRect(
            x: drawingBounds.minX + 12,
            y: drawingBounds.minY + yOffset,
            width: drawingBounds.width - 24,
            height: EventEntity.itemHeight
        )

        // 绿圈中心（用于计算红圈中心）
        let greenCenterX = itemRect.maxX - circleRadius - 8
        let greenCenterY = itemRect.midY

        // 红圈中心：位于绿圈左侧（间距 + 一个直径）
        let redCenterX = greenCenterX - (2 * circleRadius + spacing)
        let redCenterY = greenCenterY

        // 命中检测
        let dx = point.x - redCenterX
        let dy = point.y - redCenterY
        if (dx * dx + dy * dy) <= circleRadius * circleRadius {
            let originalIndex = records.count - 1 - index
            return originalIndex
        }

        yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
        if itemRect.minY > drawingBounds.maxY { break }
    }
    return nil
}
```

### 3) Tap handling to toggle red link mode and set anchoring
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesBegan(_:with:)
// Purpose: Toggle red link mode on red circle tap, reuse anchoring logic, consume touch to avoid scrolling.
override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        let touchLocation = touch.location(in: self)
        latestTouchPositions[touch] = touchLocation

        // 优先检测红色圆圈
        if let redIndex = checkRedCircleTap(at: touchLocation) {
            if redLinkSourceIndex == redIndex {
                // 再次点击同一红圈：关闭红圈连线模式
                redLinkSourceIndex = nil
                if anchoredIndex == redIndex && touchResponders.values.first(where: { $0 is CircleResponder }) == nil {
                    anchoredIndex = nil
                    anchoredEdge = .none
                    setNeedsDisplay()
                    Debugger.log("📌 清除锚定行 (红圈关闭)")
                }
                Debugger.log("🔴 [红圈点击] 退出连线模式: #\(redIndex)")
            } else {
                // 进入红圈连线模式并锚定
                redLinkSourceIndex = redIndex
                anchoredIndex = redIndex
                anchoredEdge = .none
                setNeedsDisplay()
                Debugger.success("🔴 [红圈点击] 进入连线模式: #\(redIndex)")
                Debugger.log("📌 设定锚定行(红圈): #\(redIndex)")
            }

            // 吃掉本次触摸，避免触发滚动
            class RedTapResponder: TouchResponder {
                func handleMove(touch: UITouch, in view: UIView) {}
                func handleEnd(touch: UITouch) {}
            }
            touchResponders[touch] = RedTapResponder()
            continue
        }

        // ... 原有绿色圆圈/滚动分支保持不变 ...
    }
}
```

### 4) Draw red circle next to green circle (normal and pinned)
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_:)
// Purpose: For each row, draw a red circle to the left of the green circle; also for the pinned row.
// 普通项中的绘制：
let circleRadius: CGFloat = 12
let circleCenterX = itemRect.maxX - circleRadius - 8
let circleCenterY = itemRect.midY
context.setFillColor(UIColor.green.cgColor)
context.fillEllipse(in: CGRect(x: circleCenterX - circleRadius, y: circleCenterY - circleRadius, width: circleRadius * 2, height: circleRadius * 2))
// 红色圆形（绿圈左侧8px+直径）
let spacing: CGFloat = 8
let redCenterX = circleCenterX - (2 * circleRadius + spacing)
context.setFillColor(UIColor.red.cgColor)
context.fillEllipse(in: CGRect(x: redCenterX - circleRadius, y: circleCenterY - circleRadius, width: circleRadius * 2, height: circleRadius * 2))

// 锚定项中的绘制：同上（使用 pinnedRect）
```

### 5) Blue highlight under touches during red link mode
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_:)
// Purpose: While in red link mode, highlight rows under current touches in light blue (excluding source row); no lines.
if let source = redLinkSourceIndex, !latestTouchPositions.isEmpty {
    var highlightIndices = Set<Int>()
    for point in latestTouchPositions.values {
        if let idx = indexAt(point: point), idx >= 0, idx < records.count, idx != source {
            highlightIndices.insert(idx)
        }
    }
    if !highlightIndices.isEmpty {
        context.saveGState()
        let overlayColor = UIColor.systemBlue.withAlphaComponent(0.15).cgColor
        for idx in highlightIndices {
            let rectToHighlight: CGRect
            if let aIndex = anchoredIndex, aIndex == idx, anchoredEdge != .none {
                rectToHighlight = anchoredPinnedRect(in: drawingBounds)
            } else {
                let reversedIndex = records.count - 1 - idx
                let y = drawingBounds.minY + edgePadding - contentOffset + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
                rectToHighlight = CGRect(x: drawingBounds.minX + 12, y: y, width: drawingBounds.width - 24, height: EventEntity.itemHeight)
            }
            context.setFillColor(overlayColor)
            context.fill(rectToHighlight)
        }
        context.restoreGState()
    }
}
```

## Behavior
- Tap red circle to enter/exit red link mode on that row.
- Red link mode:
  - The tapped row becomes anchored; as you scroll, it pins to top/bottom edges when approaching limits.
  - Rows under any active touch get blue overlay (excluding source row). No connection lines are drawn.
- Green circle drag continues to draw dashed lines and red overlay highlights.
- Red mode touch is consumed and won’t trigger scroll on that finger; other touches can still scroll.

## Test Steps
1. Tap a row’s red circle → enters link mode; source row pins on scroll edges.
2. Touch and move over other rows → those rows get light blue overlays; no lines.
3. Tap the same red circle again → exit link mode; pinned state clears if no other circle drag is active.
4. Verify green circle drag still shows dashed line and red overlay behavior.
5. Multi-touch: One finger in red mode, another finger can still scroll; blue overlays follow the moving finger.

## Notes
- Reuses existing anchoring logic (`anchoredIndex`, `anchoredEdge`, and `anchoredPinnedRect`).
- Red and green modes can coexist; we can make them mutually exclusive if desired.
- If you want haptic feedback on red mode entry/exit, we can add UIImpactFeedbackGenerator calls similarly to the green circle entry logic.

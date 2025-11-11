# EventList iOS: Pinned Circle Hit-Test + Single Red Source Rule

- Timestamp: 2025-11-11 19:00:28
- Purpose: Fix circle hit-testing when a row is pinned (anchored) at the edge, and enforce a single active red-circle link mode source that cannot be switched by tapping another row.
- Scope: `Thread_Ver_0/EventMap/EventList.swift` (iOS `EventListDrawView`)

## Summary
- Pinned hit-test: When a row is anchored and drawn as a pinned (floating) cell at the top/bottom, both the green and red circles now respond to taps at the pinned position.
- Single red source: If one row is already in red link mode, tapping a different row’s red circle has no effect; only tapping the same row’s red circle toggles off and also clears anchoring, matching green drag release semantics.

## Changes

### 1) Pinned position hit-test for green circle
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: checkCircleTap(at:)
// Purpose: First test the anchored pinned rect’s green circle before testing scrolled positions.
// 优先检测：若存在锚定并贴靠在边缘，则使用固定 rect 的绿圈命中
let drawingWidth = customWidth ?? bounds.width
let drawingHeight = customHeight ?? bounds.height
let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: drawingHeight)

// pinned circle center
let circleRadius: CGFloat = 12
if let aIndex = anchoredIndex, anchoredEdge != .none {
    let pinnedRect = anchoredPinnedRect(in: drawingBounds)
    let circleCenterX = pinnedRect.maxX - circleRadius - 8
    let circleCenterY = pinnedRect.midY
    let dx = point.x - circleCenterX
    let dy = point.y - circleCenterY
    if (dx*dx + dy*dy) <= circleRadius*circleRadius {
        return aIndex
    }
}

// ... fallback to normal per-item testing with contentOffset
```

### 2) Pinned position hit-test for red circle
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: checkRedCircleTap(at:)
// Purpose: First test the anchored pinned rect’s red circle before testing scrolled positions.
// 优先检测：若存在锚定并贴靠在边缘，则使用固定 rect 的红圈命中
let drawingWidth = customWidth ?? bounds.width
let drawingHeight = customHeight ?? bounds.height
let drawingBounds = CGRect(x: 0, y: 0, width: drawingWidth, height: drawingHeight)

let circleRadius: CGFloat = 12
let spacing: CGFloat = 8
if let aIndex = anchoredIndex, anchoredEdge != .none {
    let pinnedRect = anchoredPinnedRect(in: drawingBounds)
    let greenCenterX = pinnedRect.maxX - circleRadius - 8
    let greenCenterY = pinnedRect.midY
    let redCenterX = greenCenterX - (2 * circleRadius + spacing)
    let redCenterY = greenCenterY
    let dx = point.x - redCenterX
    let dy = point.y - redCenterY
    if (dx*dx + dy*dy) <= circleRadius*circleRadius {
        return aIndex
    }
}

// ... fallback to normal per-item testing with contentOffset
```

### 3) Enforce single active red source (no switching)
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesBegan(_:with:)
// Purpose: If red link mode is active on row A, tapping row B’s red circle does nothing. Only tapping A toggles off and clears anchoring.
if let redIndex = checkRedCircleTap(at: touchLocation) {
    // 若已存在红圈连线模式，且点击的不是同一行，则忽略（不切换源行）
    if let activeSource = redLinkSourceIndex, activeSource != redIndex {
        Debugger.log("🔴 [红圈点击] 已存在连线源 #\(activeSource)，忽略对 #\(redIndex) 的点击")
        class RedTapBlocker: TouchResponder { func handleMove(touch: UITouch, in view: UIView) {}; func handleEnd(touch: UITouch) {} }
        touchResponders[touch] = RedTapBlocker()
        continue
    }

    if redLinkSourceIndex == redIndex {
        // 再次点击同一红圈：关闭模式并清除贴靠
        redLinkSourceIndex = nil
        if anchoredIndex == redIndex {
            anchoredIndex = nil
            anchoredEdge = .none
            setNeedsDisplay()
            Debugger.log("📌 清除锚定行 (红圈关闭，统一行为)")
        }
        Debugger.log("🔴 [红圈点击] 退出连线模式: #\(redIndex)")
    } else {
        // 激活红圈连线模式并锚定
        redLinkSourceIndex = redIndex
        anchoredIndex = redIndex
        anchoredEdge = .none
        setNeedsDisplay()
        Debugger.success("🔴 [红圈点击] 进入连线模式: #\(redIndex)")
        Debugger.log("📌 设定锚定行(红圈): #\(redIndex)")
    }

    // 吃掉本次触摸，避免触发滚动
    class RedTapResponder: TouchResponder { func handleMove(touch: UITouch, in view: UIView) {}; func handleEnd(touch: UITouch) {} }
    touchResponders[touch] = RedTapResponder()
    continue
}
```

## Behavior
- Pinned circles respond:
  - Green/red circles on a pinned (floating) row can be tapped as expected.
- Red mode source is single and sticky:
  - If a row is already in red link mode, tapping another row’s red circle does nothing.
  - Tapping the same row’s red circle exits red mode and clears anchoring.

## Test Steps
1. Enter red link mode on row A, scroll until A pins at the top.
   - Tap the pinned red circle → exits red mode and A unpins.
2. Re-enter red mode on row A, then tap row B’s red circle.
   - Nothing happens; source stays A.
3. With a row pinned, tap its green circle.
   - Green circle should respond (drag/interaction begins as usual).

## Notes
- These changes complement earlier updates: blue highlight for the red/green source row and consistent clearing of anchoring on mode exit.
- All logic remains contained within EventListDrawView; macOS counterpart is unaffected.

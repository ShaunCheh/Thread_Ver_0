## EventList: Unified LinkingState Implementation (Red/Green)

Date: 2025-11-11 21:31:38

### 概要 / Summary

- CN: 将红圈“连线模式”和绿圈“拖线模式”统一为 LinkingState，蓝色高亮仅由单一来源 sourceIndex 控制，开始绿模式时自动退出红模式；多指绿模式通过计数管理，最后一指结束时清理状态与锚定。
- EN: Unified red link mode and green drag mode into one LinkingState. Blue highlight now derives from a single sourceIndex. Starting green mode auto-exits red mode; multi-touch green mode is reference-counted and clears state and anchoring when the last touch ends.

---

### 变更点 / Changes

- 新增 LinkingMode/LinkingState 并引入 `linkingState: LinkingState?`
- 移除 `redLinkSourceIndex` 以及依赖其的绘制与逻辑
- touchesBegan：
  - 红圈点击：切换红模式（同一行二次点击退出）；绿模式时忽略红圈
  - 绿圈点击：若处于红模式则先退出红模式；进入/累加绿模式计数
- touchesEnded/Cancelled：绿模式计数减至 0 时清空状态，并清除锚定，打印“蓝色高亮恢复”日志
- draw(_:)：蓝色高亮仅依据 `linkingState.sourceIndex`，保留虚线与浅红进入高亮逻辑

---

### 关键代码 / Key Code

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Section: State Model
// 功能：引入统一的红/绿模式状态，取代分散的红圈源索引与多源蓝高亮。
private enum LinkingMode { case red, green }
private struct LinkingState {
    var mode: LinkingMode      // .red 或 .green
    var sourceIndex: Int       // 蓝色高亮的唯一来源行
    var greenTouchCount: Int   // 活动的绿模式触点数量
}
private var linkingState: LinkingState? = nil
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: clearAnchoringFor(_ index: Int)
// 功能：清除与给定行相关的锚定与固定状态，并触发重绘（用于模式退出时保持行为一致）。
private func clearAnchoringFor(_ index: Int) {
    if anchoredIndex == index {
        anchoredIndex = nil
        anchoredEdge = .none
        setNeedsDisplay()
        Debugger.log("📌 清除锚定行 (统一)")
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: touchesBegan(_:with:)
// 功能：统一红/绿入口逻辑；红圈点击进入/退出红模式；绿圈点击可打断红模式并进入/累加绿模式。
// 片段：红圈分支
if let redIndex = checkRedCircleTap(at: touchLocation) {
    Debugger.log("🔴 [红圈点击] 行: #\(redIndex)")
    if let ls = linkingState {
        switch ls.mode {
        case .red:
            if ls.sourceIndex == redIndex {
                // 退出红模式
                linkingState = nil
                clearAnchoringFor(redIndex)
                Debugger.log("🔴 [红圈点击] 退出连线模式: #\(redIndex)")
                Debugger.log("🔵 [蓝高亮恢复] 行: #\(redIndex) (红圈模式)")
                setNeedsDisplay()
            } else {
                // 已有来源，忽略其他行
                Debugger.log("🔴 [红圈点击] 已存在连线源 #\(ls.sourceIndex)，忽略对 #\(redIndex) 的点击")
            }
        case .green:
            // 绿模式活动中，忽略红圈
            Debugger.log("🔴 [红圈点击] 忽略（绿模式活动中），tap=#\(redIndex)")
        }
    } else {
        // 激活红模式并锚定
        linkingState = LinkingState(mode: .red, sourceIndex: redIndex, greenTouchCount: 0)
        anchoredIndex = redIndex
        anchoredEdge = .none
        setNeedsDisplay()
        Debugger.success("🔴 [红圈点击] 进入连线模式: #\(redIndex)")
        Debugger.log("📌 设定锚定行(红圈): #\(redIndex)")
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: touchesBegan(_:with:)
// 功能：绿圈按下开始绿模式；若红模式存在则先退出红模式并清锚定；多指时递增计数。
// 片段：绿圈分支
if let tappedIndex = checkCircleTap(at: touchLocation) {
    Debugger.log("🟢 [绿圈点击] 行: #\(tappedIndex)")
    if let ls = linkingState, ls.mode == .red {
        Debugger.log("🟢 [绿圈开始] 自动退出红模式 src=#\(ls.sourceIndex)")
        clearAnchoringFor(ls.sourceIndex)
        linkingState = nil
    }
    if linkingState == nil {
        linkingState = LinkingState(mode: .green, sourceIndex: tappedIndex, greenTouchCount: 1)
    } else if var ls = linkingState {
        ls.mode = .green
        ls.greenTouchCount += 1
        linkingState = ls
    }
    setNeedsDisplay()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: touchesEnded(_:with:)
// 功能：绿模式触点减少；当 greenTouchCount 归零时，清除蓝高亮与锚定并退出状态。
if let circleResponder = responder as? CircleResponder {
    Debugger.log("🟢 [绿圈松开] 行: #\(circleResponder.circleIndex)")
    removeLineState(for: touch)
    if var ls = linkingState, ls.mode == .green {
        ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
        if ls.greenTouchCount == 0 {
            Debugger.log("🔵 [蓝高亮恢复] 行: #\(ls.sourceIndex) (绿圈模式)")
            clearAnchoringFor(ls.sourceIndex)
            linkingState = nil
            setNeedsDisplay()
        } else {
            linkingState = ls
        }
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: draw(_ rect: CGRect)
// 功能：蓝色高亮统一由 linkingState.sourceIndex 决定；保留虚线与浅红“进入高亮”的绘制。
if let ls = linkingState, ls.sourceIndex >= 0, ls.sourceIndex < records.count {
    context.saveGState()
    let overlayColor = UIColor.systemBlue.withAlphaComponent(0.15).cgColor
    let idx = ls.sourceIndex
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
    context.restoreGState()
}
```

---

### 验证 / Validation

- 构建与类型检查：PASS（针对 `EventList.swift` 未发现错误）
- 日志：
  - 红圈二次点击退出、蓝高亮恢复；绿圈松开最后一指蓝高亮恢复；开始绿模式时自动退出红模式
  - 滚动与圆圈移动日志保持单行，便于阅读

---

### 后续 / Next Steps

- 可配置策略：
  - 绿模式多指时是否切换 sourceIndex 为最后按下的行
  - 绿模式结束后是否回退到红模式（保留蓝高亮）或完全清空（当前）
- macOS 端可选择对齐同样的统一状态逻辑（当前未变更）

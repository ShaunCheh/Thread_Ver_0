## EventList: 状态机调整与连线黄色高亮 / State Machine Adjustment & Linking Yellow Highlight

Date: 2025-11-11 21:46:26

### 概要 / Summary

- CN: 将原先统一 LinkingState（红/绿）调整为“被选中状态”(红圈) 与 “连线状态”(绿圈) 的独立状态机：红圈点击切换选中；绿圈按下进入连线，松开退出。连线期间使用黄色高亮源行；被选中状态使用蓝色高亮，且在连线活动时暂时隐藏。两种状态均支撑锚定贴靠悬浮，优先级为：连线 > 被选中。
- EN: Refactored the combined LinkingState into two distinct states: Selected (red circle toggle) and Linking (green touch session). Red tap toggles selection; green press enters linking, release exits linking. Linking source is highlighted in yellow; selected row in blue only when not linking. Both states support edge anchoring; precedence: linking > selected.

---

### 变更列表 / Change List

1. 引入 `selectedIndex` 表示红圈“被选中”行。
2. 将 `linkingState` 缩减为仅表示绿圈“连线状态” (mode 固定为 .green).
3. 新增 `refreshAnchoring()` 按优先级刷新锚定行：连线源 > 被选中行 > 清空。
4. `touchesBegan`：
   - 红圈点击：若正在连线则忽略，否则切换选中行并刷新锚定。
   - 绿圈点击：创建/累加连线状态（计数 greenTouchCount），并刷新锚定到源行。
5. `touchesEnded` / `touchesCancelled`：绿圈触点计数减至 0 时退出连线并恢复或清理锚定。
6. `draw(_:)`：黄色高亮用于 active linking；蓝色高亮仅在非连线且有选中时绘制。
7. 提升可读性：高亮逻辑分层、状态切换日志明确（进入/离开被选中、进入/结束/取消连线）。

---

### 关键代码 / Key Code

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Section: State Definitions
// Purpose: Define independent selected (red) and linking (green) states; linking only tracks green session touches.
private enum LinkingMode { case green }
private struct LinkingState { var mode: LinkingMode; var sourceIndex: Int; var greenTouchCount: Int }
private var linkingState: LinkingState? = nil
private var selectedIndex: Int? = nil // 红圈“被选中”状态源行 (蓝色高亮)
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: refreshAnchoring()
// Purpose: Anchor precedence: linking source > selected row > none; updates drawing.
private func refreshAnchoring() {
    if let ls = linkingState, ls.mode == .green {
        anchoredIndex = ls.sourceIndex
        anchoredEdge = .none
        Debugger.log("📌 设定锚定行(连线): #\(ls.sourceIndex)")
    } else if let s = selectedIndex {
        anchoredIndex = s
        anchoredEdge = .none
        Debugger.log("📌 设定锚定行(被选中): #\(s)")
    } else {
        if anchoredIndex != nil { Debugger.log("📌 清除锚定行(无状态)") }
        anchoredIndex = nil
        anchoredEdge = .none
    }
    setNeedsDisplay()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: touchesBegan(_:with:)
// Purpose: Red tap toggles selected state unless linking active; green tap starts/increments linking session.
if let redIndex = checkRedCircleTap(at: touchLocation) {
    Debugger.log("🔴 [红圈点击] 行: #\(redIndex)")
    if let ls = linkingState, ls.mode == .green {
        Debugger.log("🔴 [红圈点击] 忽略（连线状态活动中），tap=#\(redIndex)")
        // consume touch without scroll
    } else {
        if selectedIndex == redIndex {
            selectedIndex = nil
            Debugger.log("🔴 [红圈点击] 离开被选中: #\(redIndex)")
        } else {
            selectedIndex = redIndex
            Debugger.success("🔴 [红圈点击] 进入被选中: #\(redIndex)")
        }
        refreshAnchoring()
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: touchesBegan(_:with:)
// Purpose: Green circle start enters/increments linking; anchors source.
if let tappedIndex = checkCircleTap(at: touchLocation) {
    Debugger.log("🟢 [绿圈点击] 行: #\(tappedIndex)")
    if linkingState == nil {
        linkingState = LinkingState(mode: .green, sourceIndex: tappedIndex, greenTouchCount: 1)
    } else if var ls = linkingState {
        ls.greenTouchCount += 1
        linkingState = ls
    }
    refreshAnchoring()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: touchesEnded(_:with:)
// Purpose: Decrement green touch count; when zero exit linking and restore anchoring based on selection.
if let circleResponder = responder as? CircleResponder {
    Debugger.log("🟢 [绿圈松开] 行: #\(circleResponder.circleIndex)")
    removeLineState(for: touch)
    if var ls = linkingState, ls.mode == .green {
        ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
        if ls.greenTouchCount == 0 {
            Debugger.log("🟢 [连线结束] 源: #\(ls.sourceIndex)")
            linkingState = nil
            refreshAnchoring()
        } else { linkingState = ls }
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: draw(_ rect: CGRect)
// Purpose: Paint yellow when linking active; blue only when not linking.
// 黄色高亮：连线状态下，源行使用黄色覆盖以示区分
if let ls = linkingState, ls.sourceIndex >= 0, ls.sourceIndex < records.count {
    context.saveGState()
    let overlayColor = UIColor.systemYellow.withAlphaComponent(0.18).cgColor
    // compute rect (anchored or scrolled)
    // ... (see full file for detailed rect calculation)
    context.setFillColor(overlayColor)
    context.fill(rectToHighlight)
    context.restoreGState()
}
// 蓝色高亮：仅用于红圈“被选中状态”的行（当未处于连线状态时显示）
if linkingState == nil, let idx = selectedIndex, idx >= 0, idx < records.count { /* blue overlay */ }
```

---

### 行为验证 / Behavior Validation

- 状态转移 1: 红圈(选中) → 绿圈(连线) → 松手(连线结束, 恢复选中) → 红圈(取消选中)
- 状态转移 2: 绿圈(连线) → 松手(连线结束, 无选中则清除锚定)
- 连线期间：黄色覆盖；选中隐藏但仍保留逻辑（结束后自动恢复蓝色显示与锚定）
- 锚定：在滚动到边缘时悬浮，退出状态后根据优先级更新或清理

---

### 后续建议 / Next Suggestions

- 可加入：在多指绿模式中允许最后按下的绿圈更新 sourceIndex。
- 可加入：红圈在连线期间显示不同边框提示被暂时“覆盖”。
- macOS 版本对齐此状态机与高亮策略。

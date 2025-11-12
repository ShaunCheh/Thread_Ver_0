## EventList: 锚定需求栈实现 / Anchor Stack Implementation

Date: 2025-11-12 08:25:43

### 背景 / Background

- 之前使用优先级刷新（连线优先于选中）直接覆盖 `anchoredIndex`，在状态交替与结束时存在锚定丢失、重建顺序不直观的问题。
- 需求：将“需要锚定”的条件抽象为一个栈（Stack）：`selected` 先入栈，`linking` 后入栈；结束连线时 pop；若栈为空则清除锚定，否则保持或切换到栈顶行。

### 目标 / Goals

- 明确锚定来源层级，减少条件分支耦合。
- 在同一行跨状态（选中→连线→连线结束）保持 edge 悬浮（top/bottom）不丢失。
- 支持未来扩展更多锚定层（例如“预览”、“拖拽”）。

### 数据结构 / Data Structures

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Section: State Definitions (Anchor Stack)
// Purpose: Represent layered anchoring requests with LIFO semantics.
private enum AnchorLayerType { case selected, linking }
private struct AnchorLayer { let type: AnchorLayerType; let index: Int }
private var anchorStack: [AnchorLayer] = []
```

### API / Helpers

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: pushSelected(_ index: Int)
// Purpose: Push or replace the selected layer, then update anchoring from stack.
private func pushSelected(_ index: Int) {
    anchorStack.removeAll { $0.type == .selected }
    anchorStack.append(AnchorLayer(type: .selected, index: index))
    updateAnchoringFromStack(reason: "选中入栈")
}

// File: Thread_Ver_0/EventMap/EventList.swift
// Function: popSelected(_ index: Int)
// Purpose: Remove the matching selected layer (if any) and refresh anchoring.
private func popSelected(_ index: Int) {
    let before = anchorStack
    anchorStack.removeAll { $0.type == .selected && $0.index == index }
    if before.count != anchorStack.count { updateAnchoringFromStack(reason: "选中出栈") }
}

// File: Thread_Ver_0/EventMap/EventList.swift
// Function: pushLinking(_ index: Int)
// Purpose: Append a linking layer (may duplicate selected index) and refresh anchoring.
private func pushLinking(_ index: Int) {
    anchorStack.append(AnchorLayer(type: .linking, index: index))
    updateAnchoringFromStack(reason: "连线入栈")
}

// File: Thread_Ver_0/EventMap/EventList.swift
// Function: popLinking(_ index: Int)
// Purpose: Remove the top-most matching linking layer and refresh anchoring.
private func popLinking(_ index: Int) {
    let before = anchorStack
    if let lastIdx = anchorStack.lastIndex(where: { $0.type == .linking && $0.index == index }) {
        anchorStack.remove(at: lastIdx)
    }
    if before.count != anchorStack.count { updateAnchoringFromStack(reason: "连线出栈") }
}

// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateAnchoringFromStack(reason: String)
// Purpose: Recompute anchoredIndex & anchoredEdge based on stack top; preserve edge when index unchanged.
private func updateAnchoringFromStack(reason: String) {
    let prevIndex = anchoredIndex
    let prevEdge = anchoredEdge
    let top = anchorStack.last
    if let layer = top {
        anchoredIndex = layer.index
        if prevIndex == layer.index {
            anchoredEdge = prevEdge // preserve floating
            Debugger.log("📌 锚定保持 idx=#\(layer.index) edge=\(anchoredEdge == .none ? \"none\" : (anchoredEdge == .top ? \"top\" : \"bottom\")) 原因: \(reason)")
        } else {
            anchoredEdge = .none
            let tag = layer.type == .linking ? "连线" : "选中"
            Debugger.log("📌 锚定切换 idx=#\(layer.index) edge=none 类型: \(tag) 原因: \(reason)")
        }
    } else {
        anchoredIndex = nil
        anchoredEdge = .none
        Debugger.log("📌 锚定清除 (栈空) 原因: \(reason)")
    }
    setNeedsDisplay()
}
```

### 触摸事件整合 / Touch Integration

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesBegan(_:with:)
// Purpose: Red tap toggles selected (push/pop); green tap starts linking (push) or increments count.
if let redIndex = checkRedCircleTap(at: touchLocation) {
    if let ls = linkingState { /* linking active: ignore red */ }
    else if selectedIndex == redIndex { selectedIndex = nil; popSelected(redIndex) }
    else { selectedIndex = redIndex; pushSelected(redIndex) }
}

if let tappedIndex = checkCircleTap(at: touchLocation) {
    if linkingState == nil { linkingState = LinkingState(mode: .green, sourceIndex: tappedIndex, greenTouchCount: 1); pushLinking(tappedIndex) }
    else if var ls = linkingState { ls.greenTouchCount += 1; linkingState = ls }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesEnded(_:with:)
// Purpose: When last green touch ends: pop linking layer; selection layer (if any) resumes anchoring.
if var ls = linkingState, ls.mode == .green {
    ls.greenTouchCount -= 1
    if ls.greenTouchCount == 0 { popLinking(ls.sourceIndex); linkingState = nil } else { linkingState = ls }
}
```

### 行为 / Behavior

- 选中行 → 入栈 (selected) → 锚定该行。
- 进入连线 → 入栈 (linking) → 栈顶切换为连线层，若同索引保持悬浮 edge。
- 连线结束 → 出栈 (linking) → 栈顶回到 selected 层（或栈空解绑）。
- 多层同索引：悬浮 edge 保留，避免视觉跳动。
- 清空栈：锚定完全移除。

### 验证 / Validation

用例：选中行后滚动至悬浮 → 进入连线（保持悬浮） → 松开连线（继续悬浮、颜色回蓝） → 取消选中（锚定清除）。

### 后续扩展 / Next

- 可添加第三层类型（例如 dragPreview）。
- 在 pop 时若 top index 改变，可选择自动计算是否立即 re-pin 到边缘。
- 按需添加调试命令打印当前 anchorStack 内容。

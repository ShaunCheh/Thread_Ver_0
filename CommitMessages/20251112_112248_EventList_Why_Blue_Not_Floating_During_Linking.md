# 20251112_112248 连线期间蓝色选中为何不悬浮 / Why Blue Selected Row Does Not Float During Linking

## 摘要 / Summary
问题：在 A 行被红圈选中（蓝色高亮并可悬浮）后，开始在 B 行进行连线（linkingState 活动），此时 A 行仍然蓝色可见，但不会悬浮，直到结束连线并轻微滚动后才恢复悬浮。
When A is selected (blue and floating) and you start linking on B, A remains blue but stops floating until linking ends and you slightly scroll.

## 结论 / TL;DR
- 悬浮是“锚定栈栈顶”唯一驱动的结果：栈顶是谁，`anchoredIndex` 就是谁。
- 进入连线时，`pushLinking(B)` 使 B 成为栈顶 → `anchoredIndex = B`，A 即失去悬浮资格。
- 蓝色可见性与悬浮解耦：蓝色只是绘制覆盖；悬浮取决于 `anchoredIndex/anchoredEdge`。
- 连线结束后栈顶切回 A，但 `anchoredEdge` 被重置为 `.none`，需经由滚动的 `updateAnchorPinning` 才重新决定吸顶/吸底。

---

## 代码与行为对应 / Code–Behavior Mapping

### 1) 栈顶决定谁悬浮 / Stack top owns the floating
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateAnchoringFromStack(reason: String)
// 作用：根据锚定栈顶部层更新 anchoredIndex/anchoredEdge；顶层改变时清空 edge
// The top-of-stack layer sets anchoredIndex; when changing top index, anchoredEdge resets.
private func updateAnchoringFromStack(reason: String) {
    let prevIndex = anchoredIndex
    let prevEdge = anchoredEdge
    let top = anchorStack.last
    if let layer = top {
        anchoredIndex = layer.index
        if prevIndex == layer.index {
            anchoredEdge = prevEdge // 顶部未变：保留边缘吸附
        } else {
            anchoredEdge = .none    // 顶部改变：清空吸附，等待滚动重新判断
        }
    } else {
        anchoredIndex = nil
        anchoredEdge = .none
    }
    setNeedsDisplay()
}
```

### 2) 进入连线把 B 压到栈顶 / Pushing linking puts B on top
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesBegan(_:with:)
// 作用：点击绿圈进入连线，pushLinking(sourceIndex) → 栈顶可能从 A 切换到 B
// When green circle is tapped, we push a linking layer for B, making B the top.
if let tappedIndex = checkCircleTap(at: touchLocation) {
    // ...
    if linkingState == nil {
        linkingState = LinkingState(mode: .green, sourceIndex: tappedIndex, greenTouchCount: 1)
        pushLinking(tappedIndex)  // 栈顶：B
    } else if var ls = linkingState {
        ls.greenTouchCount += 1
        linkingState = ls
    }
}
```

### 3) 悬浮边缘只在滚动时判定 / Edge pinning is recomputed on scroll
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateAnchorPinning(oldOffset:newOffset:)
// 作用：滚动过程中为 anchoredIndex 判定是否吸顶/吸底；不在栈切换时立即判定
// Pinning (top/bottom) is decided during scroll events, not immediately on stack change.
fileprivate func updateAnchorPinning(oldOffset: CGFloat, newOffset: CGFloat) {
    guard let aIndex = anchoredIndex else { anchoredEdge = .none; return }
    // 计算 aIndex 在内容中的位置，给 anchoredEdge 赋值 .top / .bottom / .none
    // ... 省略：根据 itemMinY/itemMaxY 与边缘的关系判定 ...
}
```

### 4) 结束连线切回 A 但 edge 被清空 / Ending linking switches back to A with edge cleared
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesEnded(_:with:)
// 作用：连线触点归零后 popLinking(B)，栈顶回到 A；updateAnchoringFromStack 将 edge 清空为 .none
// After popLinking, top returns to A; edge resets and needs a subsequent scroll to re-pin.
override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        // ...
        if var ls = linkingState, ls.mode == .green {
            ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
            if ls.greenTouchCount == 0 {
                popLinking(ls.sourceIndex) // 栈顶回到 A
                linkingState = nil
            } else {
                linkingState = ls
            }
        }
    }
}
```

---

## 关键点 / Key Points
- 单栈顶模型：任何时刻只有“一个”锚定行可悬浮，来自栈顶层（连线优先于选中）。
- 悬浮判断延迟：`anchoredEdge` 的 top/bottom 是滚动时动态判断的，不在出栈/入栈瞬间预计算。
- 蓝色解耦：蓝色只是绘制标识，不会影响悬浮与否。
- 特例：若连线源与选中行相同（A 自连），则栈顶未变，`anchoredEdge` 会被保留，因而仍可持续悬浮。

## 结论 / Conclusion
连线期间蓝色选中行不悬浮，源于“锚定权”被连线源占据（栈顶=连线层），而悬浮边缘只在滚动时为当前栈顶判定，与蓝色可见性无关。这与现有锚定栈设计一致。
The selected blue row doesn’t float during linking because the linking source owns the anchoring while it’s on top of the stack, and pinning is recomputed on scroll for the current top only; blue visibility does not affect anchoring.

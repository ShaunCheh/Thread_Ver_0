# 20251112_111245 被选中/连线/悬浮 行为分析 / Selected–Linking–Anchoring Behavior Analysis

## 摘要 / Summary
复现流程：点击 A 行红圈 → A 行蓝色高亮并可悬浮；滚动确认 A 行悬浮；点击 B 行绿圈进入连线 → B 行黄色高亮、A 行蓝色消失；松开 B 的连线手指 → A 行蓝色恢复，但未立即悬浮，轻微滚动后才重新悬浮。
This document explains why blue highlight hides during linking and why the floating (anchoring at top/bottom) for A does not immediately restore until a slight scroll.

## 结论先行 / TL;DR
- 蓝色在连线中隐藏：绘制逻辑在 `linkingState != nil` 时抑制蓝色选中高亮（只显示黄色连线源高亮）。
- 悬浮未立即恢复：锚定栈从 B（连线）出栈切回 A（选中）时，`updateAnchoringFromStack` 会将 `anchoredEdge` 归零（`.none`），只有发生滚动时 `updateAnchorPinning` 才会基于 A 的屏幕位置重新将其固定到顶部/底部，所以需要轻微滚动一次。

---

## 代码位置与关键片段 / Code Pointers and Key Snippets

### 1) 连线中隐藏蓝色选中高亮 / Blue highlight suppressed during linking
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)  [iOS]
// 作用：当 linkingState 存在时，不绘制蓝色选中高亮；仅绘制黄色连线源高亮
// Effect: Suppress blue selection overlay while linking; show yellow for linking source only.
if let ls = linkingState, ls.sourceIndex >= 0, ls.sourceIndex < records.count {
    context.saveGState()
    let overlayColor = UIColor.systemYellow.withAlphaComponent(0.18).cgColor
    // ... compute rect for ls.sourceIndex ...
    context.setFillColor(overlayColor)
    context.fill(rectToHighlight)
    context.restoreGState()
}

// 蓝色高亮：仅在未连线时显示
if linkingState == nil, let idx = selectedIndex, idx >= 0, idx < records.count {
    context.saveGState()
    let overlayColor = UIColor.systemBlue.withAlphaComponent(0.15).cgColor
    // ... compute rect for idx ...
    context.setFillColor(overlayColor)
    context.fill(rectToHighlight)
    context.restoreGState()
}
```

### 2) 出栈切回 A 时 anchoredEdge 被清空 / anchoredEdge reset when switching stack top back to A
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateAnchoringFromStack(reason: String)
// 作用：根据锚定栈顶部层更新 anchoredIndex/anchoredEdge；当顶部索引改变时清空 edge
// Effect: When top-of-stack index changes, anchoredEdge resets to .none.
private func updateAnchoringFromStack(reason: String) {
    let prevIndex = anchoredIndex
    let prevEdge = anchoredEdge
    let top = anchorStack.last
    if let layer = top {
        anchoredIndex = layer.index
        if prevIndex == layer.index {
            // 顶部索引不变 → 保持 edge（悬浮状态）
            anchoredEdge = prevEdge
            Debugger.log("📌 锚定保持 idx=#\(layer.index) edge=... 原因: \(reason)")
        } else {
            // 顶部索引改变 → 清空 edge（不会立即悬浮）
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

### 3) 连线结束时栈行为 / Stack behavior when ending linking
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesEnded(_:with:)
// 作用：连线手指抬起时，减少 greenTouchCount，归零则 popLinking(sourceIndex)；随后刷新锚定栈
// Effect: On link end, popLinking restores previous top (A), which triggers updateAnchoringFromStack (and resets edge if top changed).
override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        // ... unlink drawing state ...
        if let responder = touchResponders[touch] as? CircleResponder {
            // ... optional edge write on hit ...
            removeLineState(for: touch)
            if var ls = linkingState, ls.mode == .green {
                ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
                if ls.greenTouchCount == 0 {
                    Debugger.log("🟡 [连线结束] 源: #\(ls.sourceIndex)")
                    popLinking(ls.sourceIndex)   // ← 切回 A 为栈顶
                    linkingState = nil
                } else {
                    linkingState = ls
                }
            }
        }
        touchResponders.removeValue(forKey: touch)
    }
}
```

### 4) 滚动时才重新决定固定边缘 / Edge pin recalculated only on scroll
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateAnchorPinning(oldOffset:newOffset:)
// 作用：仅在滚动过程中，根据锚定行在内容中的位置，决定是否吸附到顶部/底部
// Effect: Anchored edge (top/bottom) is recomputed during scroll, not when stack changes.
fileprivate func updateAnchorPinning(oldOffset: CGFloat, newOffset: CGFloat) {
    guard let aIndex = anchoredIndex else { anchoredEdge = .none; return }
    // 计算 aIndex 在内容中的 minY/maxY ...
    if itemMinY < drawingBounds.minY + edgePadding {
        anchoredEdge = .top
    } else if itemMaxY > drawingBounds.maxY - edgePadding {
        anchoredEdge = .bottom
    } else {
        anchoredEdge = .none
    }
    setNeedsDisplay()
}
```

---

## 过程解析 / Step-by-step Behavior
1) 红圈点击 A：`selectedIndex = A`，`pushSelected(A)` → 栈顶=A，`updateAnchoringFromStack` 维持或建立 A 锚定；滚动时 `updateAnchorPinning` 使其在边缘悬浮。
2) 绿圈点击 B：`linkingState = green(source=B)`，`pushLinking(B)` → 栈顶切换到 B，`updateAnchoringFromStack` 将 `anchoredEdge = .none`；绘制显示 B 黄色，且因 `linkingState != nil` 蓝色被抑制，所以 A 的蓝色暂时不显示。
3) 结束连线：`popLinking(B)` → 栈顶切回 A；`updateAnchoringFromStack` 因顶层索引从 B→A 改变，将 `anchoredEdge` 设为 `.none`；蓝色恢复显示（因为 `linkingState == nil`），但由于 `anchoredEdge` 目前为 `.none`，A 不会立即悬浮。
4) 轻微滚动：触发 `updateAnchorPinning`，基于 A 的屏幕位置将 `anchoredEdge` 设为 `.top`/`.bottom`，A 重新悬浮。

---

## 日志验证 / Logs to Confirm
- 进入连线：
  - `📌 锚定切换 idx=#B edge=none 类型: 连线 原因: 连线入栈`
  - 蓝色不显示（`linkingState != nil`），黄色覆盖 B。
- 结束连线：
  - `📌 锚定切换 idx=#A edge=none 类型: 选中 原因: 连线出栈`
  - 蓝色恢复（`linkingState == nil`），但暂不悬浮。
- 轻微滚动后：
  - `updateAnchorPinning` 将 `anchoredEdge` 置为 `.top` 或 `.bottom`，A 悬浮重现。

---

## 设计含义 / Design Implications
- 当前视觉规则：
  - 连线期间仅强调黄色“连线源”；蓝色“被选中”在连线过程中被隐藏以减少视觉冲突。
- 当前锚定规则：
  - 仅当锚定栈顶部索引不变时保持旧的 `anchoredEdge`；若顶部索引改变（如 A→B→A），会清空 edge，等待滚动来重新计算是否吸附边缘。

此行为与现有代码一致；若需要“连线期间仍显示蓝色”或“连线结束立即恢复悬浮”，可在后续改进中调整绘制条件或在出栈切回时主动计算/保留 edge。

## 复现步骤 / Repro Steps
1) 点击 A 行红圈 → A 蓝色并悬浮。
2) 滚动确认 A 处于顶部/底部悬浮。
3) 点击 B 行绿圈进入连线 → 显示 B 黄，A 蓝隐藏。
4) 抬起手指结束连线 → A 蓝恢复但未悬浮。
5) 轻微滚动 → A 悬浮恢复。

## 附注 / Notes
- 本文仅分析与记录现象及原因，未对代码进行修改。
- 所述文件与函数名均以 iOS 路径为准；macOS 实现不包含上述状态机与绘制抑制逻辑。
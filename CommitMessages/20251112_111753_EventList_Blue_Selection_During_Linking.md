# 20251112_111753 连线过程中显示蓝色选中高亮修改 / Blue Selection Visible During Linking Change

## 摘要 / Summary
本次修改调整了 `EventList` 绘制逻辑：在 `linkingState` 活动（连线进行）时也继续显示红圈选中的行的蓝色高亮，同时保留黄色连线源覆盖。黄色绘制保持在蓝色之后，使其视觉优先级更高。之前版本在连线状态下隐藏蓝色，导致选中状态暂时“消失”。
This change updates drawing so the blue selection overlay remains visible even while a linking gesture (linkingState) is active. Yellow linking-source highlighting now layers on top of blue for emphasis. Previously blue was suppressed during linking and selection appeared to vanish.

## 改动动机 / Motivation
- 选中行在连线期间仍然需要被用户识别（上下文保持）。
- 连线状态不应让用户误以为选中被取消。
- 叠加黄色在蓝色之上，形成“选中 + 当前操作”双层语义。
Maintain contextual awareness of the selected row during linking; avoid perceived deselection; layered highlight conveys both selection (blue) and active linking (yellow).

## 关键代码修改 / Key Code Changes

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
// 修改点：移除蓝色高亮的 linkingState == nil 条件；先绘制蓝色，再绘制黄色
// Change: Remove guard that hid blue during linking; draw blue first then yellow.

// 蓝色高亮：红圈“被选中状态”的行（连线过程中也显示）
// Blue selection overlay remains visible even while linkingState is active.
if let idx = selectedIndex, idx >= 0, idx < records.count {
    context.saveGState()
    let overlayColor = UIColor.systemBlue.withAlphaComponent(0.15).cgColor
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
    context.restoreGState()
}

// 黄色高亮：连线状态下，源行使用黄色覆盖（置于蓝色之上以强调连线）
// Yellow linking source overlay drawn after blue for higher emphasis.
if let ls = linkingState, ls.sourceIndex >= 0, ls.sourceIndex < records.count {
    context.saveGState()
    let overlayColor = UIColor.systemYellow.withAlphaComponent(0.18).cgColor
    let idx = ls.sourceIndex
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
    context.restoreGState()
}
```

## 行为对比 / Behavior Before vs After
| 场景 Scenario | 之前 Before | 现在 After |
|---------------|-------------|------------|
| 选中 A 后开始拖拽 B 连线 | A 蓝色消失，仅 B 黄 | A 仍蓝，B 叠加黄 |
| 多次切换连线源 | 选中蓝色频繁闪烁消失 | 蓝色稳定存在，源行黄移动 |
| 用户判断选中行 | 可能误以为取消 | 始终可见 |

## 兼容性 / Compatibility
- 不影响锚定栈逻辑与 `anchoredIndex`/`anchoredEdge` 行为。
- 与未来多选（多个蓝色）兼容，只需扩展 `selectedIndex` → `selectedIndices` 后在同一位置迭代绘制多个蓝色矩形。
No change to anchoring stack semantics; future multi-select remains straightforward.

## 风险与注意事项 / Risks & Considerations
- 蓝+黄叠加可能在某些显示器视觉对比不够，可后续引入描边或不同透明度。
- 如果源行也被选中，会出现双层覆盖但目前无性能问题（矩形填充开销极低）。
Layer blending might need tuning on different displays; performance impact negligible.

## 后续可选优化 / Optional Enhancements
1. 淡入/淡出动画 (CoreAnimation / UIViewPropertyAnimator)。
2. 将黄色改为描边而非覆盖，减少色块层级。
3. 多选实现：`selectedIndices: Set<Int>` + 循环绘制蓝色。
4. 连线源的特殊标记（小箭头或图标）。
5. 叠层顺序根据状态动态（如错误状态时红色置顶）。

## 验证 / Verification
- 编译通过（无错误）。
- 手动测试：选中 A → 连线 B → A 保持蓝色，B 叠加黄色；结束连线 A 仍蓝色（锚定行为与之前一致）。
Manual test confirmed layering; build success with no errors.

## 结论 / Conclusion
该修改增强了连线过程中的上下文可见性，使选中状态不再被临时隐藏，提高交互连续性。黄色覆盖蓝色的顺序保持“当前操作”焦点，同时不牺牲选中信息。
This change improves contextual continuity during linking by keeping selection visible; yellow retains interaction emphasis while blue shows persistent selection.

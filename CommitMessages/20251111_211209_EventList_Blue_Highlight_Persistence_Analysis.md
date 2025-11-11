# EventList: 蓝色高亮为何未消失？原因与选项分析
# EventList: Why Blue Highlight Persists? Root Cause and Options

- Timestamp: 2025-11-11 21:12:09
- Scope: iOS `EventListDrawView` — File: `Thread_Ver_0/EventMap/EventList.swift`

## 摘要 Summary
- 现象：绿圈连线松开后，继续上划，之前的行仍保持蓝色高亮，直到再次点红圈多次才消失。
- 原因：蓝色高亮来源有两个渠道：
  1) 绿圈拖拽的“源行高亮”（仅在存在拖拽触点时生效）。
  2) 红圈连线模式的“源行高亮”（只要红圈模式开启就一直生效，和触点无关）。
- 你的操作中，红圈模式仍处于开启状态，因此绿圈松开后蓝色仍由“红圈模式源行高亮”维持，直到你手动退出红圈模式。

## 根因 Root Cause
- 绿圈模式的蓝色高亮条件：`circleLineStates.isEmpty == false`（存在至少一个绿色连线触点）。
- 红圈模式的蓝色高亮条件：`redLinkSourceIndex != nil`（开启红圈连线模式）。
- 当你先开启红圈模式后，再进行绿圈拖拽：
  - 松手时，绿圈来源的蓝色会消失（日志：🔵 [蓝高亮恢复] (绿圈模式)）。
  - 但红圈模式仍开启（`redLinkSourceIndex` 未清除），于是蓝色继续存在，直到你再次点击同一红圈退出（日志：🔵 [蓝高亮恢复] (红圈模式)）。

## 代码位置 Code References

### A) 绿圈模式：源行蓝色高亮（仅在拖拽中）
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
// Purpose: 当存在绿色连线触点时，对每个源行绘制浅蓝色覆盖。
if !circleLineStates.isEmpty {
    let sourceIndices = Set(circleLineStates.values.map { $0.circleIndex }.filter { $0 >= 0 && $0 < records.count })
    if !sourceIndices.isEmpty {
        context.saveGState()
        let overlayColor = UIColor.systemBlue.withAlphaComponent(0.15).cgColor
        for idx in sourceIndices {
            // 根据是否贴靠悬浮决定使用 pinnedRect 或按照 contentOffset 计算位置
            let rectToHighlight: CGRect = {
                if let aIndex = anchoredIndex, aIndex == idx, anchoredEdge != .none {
                    return anchoredPinnedRect(in: drawingBounds)
                } else {
                    let reversedIndex = records.count - 1 - idx
                    let y = drawingBounds.minY + edgePadding - contentOffset + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
                    return CGRect(x: drawingBounds.minX + 12, y: y, width: drawingBounds.width - 24, height: EventEntity.itemHeight)
                }
            }()
            context.setFillColor(overlayColor)
            context.fill(rectToHighlight)
        }
        context.restoreGState()
    }
}
```

### B) 红圈模式：源行蓝色高亮（模式开关驱动）
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
// Purpose: 当 redLinkSourceIndex 有值时，对源行绘制浅蓝色覆盖。
if let source = redLinkSourceIndex, source >= 0, source < records.count {
    context.saveGState()
    let overlayColor = UIColor.systemBlue.withAlphaComponent(0.15).cgColor
    let rectToHighlight: CGRect = {
        if let aIndex = anchoredIndex, aIndex == source, anchoredEdge != .none {
            return anchoredPinnedRect(in: drawingBounds)
        } else {
            let reversedIndex = records.count - 1 - source
            let y = drawingBounds.minY + edgePadding - contentOffset + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
            return CGRect(x: drawingBounds.minX + 12, y: y, width: drawingBounds.width - 24, height: EventEntity.itemHeight)
        }
    }()
    context.setFillColor(overlayColor)
    context.fill(rectToHighlight)
    context.restoreGState()
}
```

## 行为梳理 Step-by-step Behavior
1) 点红圈进入红圈模式（redLinkSourceIndex = 该行）：蓝色高亮开启。
2) 再从同一行或其他行的绿圈进行拖拽：因存在 circleLineStates，蓝色也会因“绿圈源行”出现。
3) 绿圈松手：如果该源行不再有其他绿圈触点，打印“蓝高亮恢复(绿圈模式)”，但若红圈模式仍在，蓝色依然保持。
4) 再次点该行红圈退出红圈模式：打印“蓝高亮恢复(红圈模式)”，蓝色彻底消失。

## 可选方案 Options to Change Behavior

### 方案1：绿圈开始/结束时，自动退出同一行的红圈模式（互斥）
- 效果：只要对某行开始绿圈拖拽或结束拖拽，就自动 `redLinkSourceIndex = nil`（若与该行一致），避免蓝色叠加和困惑。
- 代码示例（建议点位）：
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesBegan(_:with:) — 绿圈分支命中后
// Purpose: 若红圈模式正处于同一源行，开始绿圈时自动退出红圈模式。
if let tappedIndex = checkCircleTap(at: touchLocation) {
    if let red = redLinkSourceIndex, red == tappedIndex {
        redLinkSourceIndex = nil  // 自动退出红圈模式（互斥）
        Debugger.log("🔴➡️🟢 [互斥] 绿圈开始，自动退出同一行红圈模式: #\(tappedIndex)")
    }
    // ...随后进入绿圈拖拽分支
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesEnded(_:with:) — 绿圈触点结束后
// Purpose: 若没有其他触点，且该行是红圈源行，也自动退出红圈模式。
if let circleResponder = responder as? CircleResponder {
    let idx = circleResponder.circleIndex
    let stillActive = circleLineStates.values.contains { $0.circleIndex == idx }
    if !stillActive, redLinkSourceIndex == idx {
        redLinkSourceIndex = nil
        Debugger.log("🟢➡️🔴 [互斥] 绿圈松手且无其他触点，自动退出同一行红圈模式: #\(idx)")
    }
}
```

### 方案2：保留现状，但明确 UI/日志区分蓝色来源
- 在蓝色高亮处加一个细描边或徽标，或在日志中附加来源标签（Red/Green），减少误解。
- 优点：不改变逻辑，仅增强可理解性。

## 测试建议 Test Checklist
- 场景A：仅红圈 → 蓝色持续，退出红圈后消失。
- 场景B：先红圈，再绿圈 → 绿圈松手后，若红圈仍开，蓝色应继续；退出红圈后消失。
- 场景C（若启用互斥方案）：开始绿圈时立即关闭同一行红圈；绿圈松手时也确保红圈已关闭。

## 结论 Conclusion
- 当前蓝色“未消失”并非 bug，而是“红圈模式的蓝色仍在”的合理结果。
- 若体验期望为“绿圈松手后蓝色即完全消失”，推荐启用互斥方案（方案1）。如需，我可以直接为你提交这项改动并附带回滚开关。

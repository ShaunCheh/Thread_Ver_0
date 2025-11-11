## EventList: 保持悬浮锚定（蓝→黄状态切换）/ Preserve Anchoring On Blue→Yellow Switch

Date: 2025-11-11 21:49:02

### 背景 / Background

- 现象：从“被选中”(蓝色) 切换到 “连线”(黄色) 后，原先悬浮的行不再悬浮。
- 原因：切换状态时无条件将 `anchoredEdge` 重置为 `.none`，导致已固定在边缘的行失去“悬浮”状态。

### 修复 / Fix

- 当目标锚定的行在状态切换前后保持相同索引时，保留之前的 `anchoredEdge`（top/bottom），避免悬浮丢失。
- 若切换后目标索引不同，则按原有策略重置为 `.none`，等待滚动触发新的固定逻辑。

### 代码 / Code

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: refreshAnchoring()
// Purpose: Preserve anchoredEdge when switching modes if anchoredIndex remains the same.
private func refreshAnchoring() {
    let prevIndex = anchoredIndex
    let prevEdge = anchoredEdge

    // 目标优先级：连线源 > 被选中
    let targetIndex: Int? = {
        if let ls = linkingState, ls.mode == .green { return ls.sourceIndex }
        if let s = selectedIndex { return s }
        return nil
    }()

    if let target = targetIndex {
        anchoredIndex = target
        // 若目标与之前相同，则保留原有固定边缘（避免状态切换导致悬浮丢失）
        if prevIndex == target {
            anchoredEdge = prevEdge
            if anchoredEdge != .none {
                Debugger.log("📌 保留锚定(未变更) idx=#\(target) edge=\(anchoredEdge == .top ? \"top\" : \"bottom\")")
            } else {
                Debugger.log("📌 设定锚定行(维持) idx=#\(target) edge=none")
            }
        } else {
            anchoredEdge = .none
            let tag = (linkingState != nil) ? "连线" : "被选中"
            Debugger.log("📌 设定锚定行(\(tag)) idx=#\(target) edge=none")
        }
    } else {
        if anchoredIndex != nil { Debugger.log("📌 清除锚定行(无状态)") }
        anchoredIndex = nil
        anchoredEdge = .none
    }

    setNeedsDisplay()
}
```

### 验证 / Validation

- 步骤：
  1) 点击红圈选中某行（蓝色），滚动至其贴靠悬浮；
  2) 点击绿圈进入连线（黄色）：仍保持悬浮；
  3) 松手退出连线：若仍为选中，继续悬浮；
  4) 再次点击红圈取消选中：悬浮取消。

- 结果：悬浮状态在“同一行”跨状态切换时保持；在切换至其他目标行时，按既有策略重新计算。

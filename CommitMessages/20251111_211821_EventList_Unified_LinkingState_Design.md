## EventList: Unified Linking State (Red/Green)

Date: 2025-11-11 21:18:21

### 概要 / Summary

- CN: 将红圈“连线模式”和绿圈“拖线模式”统一为一个轻量状态模型，消除蓝色高亮的歧义，简化触摸与绘制逻辑。
- EN: Consolidate red link mode and green drag mode into a single lightweight state model to remove blue highlight ambiguity and simplify touch/drawing logic.

---

### 设计要点 / Design Highlights

- 单一状态容器 Single source of truth：LinkingState 取代分散的 redLinkSourceIndex + 零散布尔标记。
- 模式 Mode：`.red` or `.green`，明确当前交互来源，避免并存冲突。
- 蓝色高亮 Blue highlight：始终由 `linkingState.sourceIndex` 决定，绘制路径唯一，不会“残留”。
- 互斥 Mutual exclusion：绿模式开始或结束可以选择性地退出红模式（策略可配置）。

---

### 最小状态模型 / Minimal State Model

文件 File: `Thread_Ver_0/EventMap/EventList.swift` 内的 `EventListDrawView`

```swift
// Purpose: Replace scattered red/green flags with a single state container.
private enum LinkingMode { case red, green }

private struct LinkingState {
    var mode: LinkingMode         // .red or .green
    var sourceIndex: Int          // Unified source row index for blue highlight
    var greenTouchCount: Int      // Active green touches; 0 means none
}

// Owned by EventListDrawView
private var linkingState: LinkingState? = nil
```

---

### 统一规则 / Unified Rules

- 蓝色高亮 Blue highlight：仅当 `linkingState != nil` 时显示在 `linkingState.sourceIndex`。
- 红模式 Red mode：
  - 首次点击某行红圈 → `linkingState = .init(mode: .red, sourceIndex: row, greenTouchCount: 0)`。
  - 再次点击同一行红圈 → 退出 `linkingState = nil`（同时清理锚定）。
  - 点击其他行红圈 → 忽略（保持单一来源）。
- 绿模式 Green mode：
  - 触发绿圈按下（任意行）→ 若当前是红模式，可选立即退出红模式（推荐），然后设为 `.green`。
  - `greenTouchCount += 1`，若 `linkingState == nil` 则 `sourceIndex = 当前行`。
  - 结束/取消绿触摸 → `greenTouchCount -= 1`；当降至 0 时：
    - 若同一行无其他绿触摸，清理蓝高亮：`linkingState = nil`（并恢复日志“蓝色高亮恢复正常”）。
    - 若希望保留蓝高亮（可选策略），可改为退回 `.red` 或保留 `.green` 视需求。

---

### 集成位置 / Integration Points

文件 File: `Thread_Ver_0/EventMap/EventList.swift`（`EventListDrawView` 内）

1) 红圈点击 Red circle tap（touchesBegan 中 red 分支）：

```swift
// Purpose: Toggle red mode on same row; ignore other rows when active.
if let ls = linkingState {
    switch ls.mode {
    case .red:
        if ls.sourceIndex == rowIndex {
            // exit red
            linkingState = nil
            clearAnchoringFor(rowIndex)
            Debugger.log("红圈模式退出，蓝色高亮恢复正常 row=\(rowIndex)")
            setNeedsDisplay()
        } else {
            // ignore tap on other row
            Debugger.log("红圈点击忽略（已有来源） src=\(ls.sourceIndex) tap=\(rowIndex)")
        }
    case .green:
        // optional: ignore during green
        Debugger.log("红圈点击忽略（绿模式活动中） tap=\(rowIndex)")
    }
} else {
    linkingState = .init(mode: .red, sourceIndex: rowIndex, greenTouchCount: 0)
    Debugger.log("红圈进入连线模式 src=\(rowIndex)")
    setNeedsDisplay()
}
```

2) 绿圈按下 Green circle down（touchesBegan 中 green 分支）：

```swift
// Purpose: Start green mode; optionally end any active red mode.
if let ls = linkingState, ls.mode == .red {
    // policy: end red when green starts
    Debugger.log("绿圈开始，自动退出红模式 src=\(ls.sourceIndex)")
    linkingState = nil
    clearAnchoringFor(ls.sourceIndex)
}

if linkingState == nil {
    linkingState = .init(mode: .green, sourceIndex: rowIndex, greenTouchCount: 1)
} else {
    // already green; increment
    linkingState!.mode = .green
    linkingState!.greenTouchCount += 1
    // 保持现有 sourceIndex 或根据策略切换为当前行
}

setNeedsDisplay()
```

3) 绿圈结束/取消 Green circle end/cancel（touchesEnded/Cancelled 中 green 分支）：

```swift
// Purpose: Decrement green touches and clear when last ends.
guard var ls = linkingState, ls.mode == .green else { return }
ls.greenTouchCount = max(0, ls.greenTouchCount - 1)
if ls.greenTouchCount == 0 {
    Debugger.log("绿圈松开，蓝色高亮恢复正常 src=\(ls.sourceIndex)")
    clearAnchoringFor(ls.sourceIndex)
    linkingState = nil
} else {
    linkingState = ls
}
setNeedsDisplay()
```

---

### 绘制逻辑 / Drawing Updates

- 蓝色高亮 Blue overlay：改为判断 `if let ls = linkingState { highlight(row: ls.sourceIndex) }`。
- 红/绿其他绘制 Red/Green visuals：保持现有红圈、绿圈、虚线、浅红进入高亮等；仅替换蓝高亮来源。

---

### 迁移步骤 / Migration Steps

1) 引入 `LinkingMode` 与 `LinkingState`，添加 `linkingState` 字段。
2) 用 `linkingState` 替换 `redLinkSourceIndex` 的读取与赋值；删除旧字段。
3) 在 touchesBegan/Moved/Ended/Cancelled 中，使用上文代码片段替换红/绿入口与退出逻辑。
4) 在 draw(_:) 中统一蓝色高亮来源。
5) 验证 pinned 命中、锚定清理与日志输出是否与预期一致。

---

### 可选策略 / Optional Policies

- 开始绿模式时是否自动退出红模式（推荐）或共存（不推荐）。
- 绿模式多点触控时是否允许切换 sourceIndex 为最后按下的那一行。
- 绿模式结束后是否回退到红模式（保留蓝高亮）或彻底清空状态（默认）。

---

### 验证清单 / Validation Checklist

- 红圈同一行二次点击能稳定进入/退出；其他行红圈点击被忽略。
- 绿圈开始时，若红模式存在则自动退出并清理锚定与蓝高亮。
- 绿圈多指操作计数正确递增/递减；最后一指结束即清空状态并打印“蓝色高亮恢复正常”。
- 绘制层次：蓝高亮仅来自 linkingState.sourceIndex；浅红进入高亮与虚线保持现状。
- Pinned 状态下红/绿命中与锚定清理无遗漏。

---

### 备注 / Notes

- 本设计为最小侵入式改造；先统一蓝高亮来源和模式互斥，再考虑更复杂的连线数据结构与交互扩展。
- 所有日志继续使用 `Debugger.log` 的单行格式以保持可读性。

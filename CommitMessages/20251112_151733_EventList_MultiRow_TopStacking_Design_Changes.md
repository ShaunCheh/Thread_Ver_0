20251112_151733_EventList_MultiRow_TopStacking_Design_Changes

**摘要**
- 本文记录：
  - 回答1：当前单行悬浮实现机制（锚定 + 贴边 + 悬浮绘制）。
  - 回答2：多行悬浮的方案调研（顶/底双插槽）。
  - 回答3：已实现的“同侧（顶部）多行堆叠悬浮”与代码修改要点。
  - 关键代码片段（含文件路径、函数名、必要注释）。

---

## 回答1：单行悬浮是如何实现的？

- 核心是“锚定 + 贴边 + 悬浮绘制”：
  - 状态：`anchoredIndex` 表示当前被锚定的行，`anchoredEdge` 表示是否贴靠 `top/bottom/none`。
  - 判定：滚动时通过 `updateAnchorPinning(oldOffset:newOffset:)` 计算该行自然位置是否越过可见区域顶/底边，进而设置 `anchoredEdge`。
  - 绘制：在内容流中遇到该行且处于贴边状态时跳过绘制，改为在顶/底位置单独绘制，这样即便内容滚动，该行也以“悬浮”形式显示。
  - 命中与高亮：对贴边位置的红/绿圈命中以及高亮区域优先使用“悬浮矩形”。
  - 锚定来源：通过 `anchorStack` 统一管理“被选中(.selected)”与“连线(.linking)”两类来源，栈顶决定当前 `anchoredIndex`。

---

## 回答2：若有两行需要贴边，有什么思路？

- 设计建议（未直接实现）：
  - 引入两个“插槽”：`pinnedTopIndex` 与 `pinnedBottomIndex`，分别用于顶部与底部悬浮各一行。
  - 每次滚动或状态变化时，依据自然位置判定“想贴顶/想贴底”，并按 `anchorStack` 优先级分配到两个插槽。
  - 冲突时保留优先级更高的行，并在绘制与命中检测中对两个插槽分别处理。

---

## 回答3：同侧（顶部）多行堆叠悬浮的实现

- 需求：多行被红圈选中后，当滚动导致其离开可见区域时，全部在“同一侧（顶部）”按索引升序堆叠悬浮（如 5、7、8 行 → 顶部依序 5、7、8）。
- 已实现（iOS）：
  - 支持“多选红圈”：`selectedIndices` 取代单一 `selectedIndex`。
  - 顶部堆叠集合：`pinnedTopIndices`，当被选中行离开可见区（上或下）时加入集合，按索引升序堆叠；回到可见区则移除。
  - 命中检测：优先命中顶部堆叠的“悬浮矩形”（红/绿圈与整行命中）。
  - 绘制：内容流中跳过“堆叠项”，统一在顶部绘制堆叠；仍兼容原有单锚贴边（避免重复绘制）。
  - 高亮：红/黄/浅红高亮均支持堆叠几何，保持交互一致性。
  - 滚动同步：滚动和栈变化时动态重算 `pinnedTopIndices`。

备注：当前策略为“离开可见区（上或下）即在顶部堆叠”。如需“仅当越过顶部才堆叠”，可调整候选计算条件。

---

## 代码修改概览（iOS）

- 新/改状态
  - `pinnedTopIndices: [Int]` 顶部堆叠集合。
  - `selectedIndices: Set<Int>` 红圈“被选中”多选集合。
  - 仍保留 `anchoredIndex/anchoredEdge` 兼容原单锚逻辑。

- 栈更新
  - 允许多个 `.selected` 层并存；`updateAnchoringFromStack` 仍以栈顶决定 `anchoredIndex`，同时计算 `pinnedTopIndices`。

- 重算逻辑
  - `computePinnedTopCandidates()`：当被选中行自然矩形脱离可见区（上或下）时加入顶部堆叠，结果按索引升序。
  - `contentOffset.didSet` 与 `updateAnchoringFromStack` 中触发重算。

- 命中检测与几何
  - `checkCircleTap`、`checkRedCircleTap`、`circleCenter(for:)`、`circleIndexAt`、`indexAt` 增加对顶部堆叠矩形的支持（优先检查堆叠）。

- 绘制
  - 内容流跳过堆叠项；统一在顶部依序绘制堆叠项（包含红/绿圆）；
  - 保留原单锚贴边绘制（若其未同时在堆叠集合中）。
  - 各类高亮覆盖优先使用堆叠矩形。

---

## 关键代码片段（带注释）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView (iOS)
// 作用：新增顶部堆叠与多选状态
private var pinnedTopIndices: [Int] = []               // 顶部堆叠集合（索引升序）
private var selectedIndices: Set<Int> = []              // 红圈多选集合
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: pushSelected(_:) / popSelected(_:)
// 作用：允许多选（不再清空其它 selected 层），并触发栈驱动更新
private func pushSelected(_ index: Int) {
    anchorStack.append(AnchorLayer(type: .selected, index: index))
    updateAnchoringFromStack(reason: "选中入栈(多选)")
}

private func popSelected(_ index: Int) {
    let before = anchorStack
    anchorStack.removeAll { $0.type == .selected && $0.index == index }
    if before.count != anchorStack.count {
        logAnchorStack(tag: "选中出栈(多选)")
        updateAnchoringFromStack(reason: "选中出栈(多选)")
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: updateAnchoringFromStack(reason:)
// 作用：栈顶仍决定单锚 anchoredIndex；同时重算顶部堆叠集合 pinnedTopIndices
private func updateAnchoringFromStack(reason: String) {
    let prevIndex = anchoredIndex
    let prevEdge = anchoredEdge

    // 底→顶去重列表，最后一个是最高优先级
    var orderedByPriority: [Int] = []
    for layer in anchorStack { if !orderedByPriority.contains(layer.index) { orderedByPriority.append(layer.index) } }

    if let topIndex = orderedByPriority.last {
        anchoredIndex = topIndex
        if prevIndex == topIndex { anchoredEdge = prevEdge } else { anchoredEdge = .none }
    } else {
        anchoredIndex = nil
        anchoredEdge = .none
    }

    // 多行顶部堆叠重算
    pinnedTopIndices = computePinnedTopCandidates()
    setNeedsDisplay()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: computePinnedTopCandidates()
// 作用：当被选中行离开可见区域（上或下）时加入顶部堆叠；结果按索引升序
private func computePinnedTopCandidates() -> [Int] {
    guard !selectedIndices.isEmpty else { return [] }
    let drawingHeight = customHeight ?? bounds.height
    let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: drawingHeight)
    let topY = drawingBounds.minY + edgePadding
    let bottomY = drawingBounds.maxY - edgePadding

    var result: [Int] = []
    for idx in selectedIndices {
        let reversedIndex = records.count - 1 - idx
        let itemMinY = drawingBounds.minY + edgePadding - contentOffset + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
        let itemMaxY = itemMinY + EventEntity.itemHeight
        if itemMaxY < topY || itemMinY > bottomY {   // 离开可见区域（上或下）
            result.append(idx)
        }
    }
    return result.sorted()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Var: contentOffset.didSet
// 作用：滚动时动态更新顶部堆叠集合
var contentOffset: CGFloat = 0 {
    didSet {
        let maxOffset = max(0, calculateTotalHeight() - (customHeight ?? bounds.height))
        contentOffset = max(0, min(contentOffset, maxOffset))
        pinnedTopIndices = computePinnedTopCandidates()   // ← 滚动重算
        setNeedsDisplay()
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: anchoredPinnedRect(in:stackOffset:)
// 作用：计算顶部堆叠第 N 条的绘制矩形
private func anchoredPinnedRect(in drawingBounds: CGRect, stackOffset: Int) -> CGRect {
    let pinnedMinY = drawingBounds.minY + edgePadding + CGFloat(stackOffset) * (EventEntity.itemHeight + EventEntity.itemSpacing)
    return CGRect(x: drawingBounds.minX + 12, y: pinnedMinY, width: drawingBounds.width - 24, height: EventEntity.itemHeight)
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: checkCircleTap(_:), checkRedCircleTap(_:)
// 作用：优先命中顶部堆叠的悬浮红/绿圈
// 摘要：若命中堆叠矩形的红/绿圈，直接返回对应的行索引
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: circleCenter(for:in:)
// 作用：若行处于顶部堆叠，返回其堆叠中心点；否则退回单锚或自然位置
private func circleCenter(for index: Int, in drawingBounds: CGRect) -> CGPoint? {
    guard index >= 0 && index < records.count else { return nil }
    if let stackPos = pinnedTopIndices.firstIndex(of: index) {
        let pinnedRect = anchoredPinnedRect(in: drawingBounds, stackOffset: stackPos)
        let r: CGFloat = 12
        return CGPoint(x: pinnedRect.maxX - r - 8, y: pinnedRect.midY)
    }
    // 单锚贴边（兼容）...
    // 自然位置 ...
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: indexAt(point:)
// 作用：优先判断顶部堆叠矩形，命中则直接返回对应索引
private func indexAt(point: CGPoint) -> Int? {
    // ... 前置计算 ...
    if !pinnedTopIndices.isEmpty {
        for (stackIdx, idx) in pinnedTopIndices.enumerated() {
            let itemRect = anchoredPinnedRect(in: drawingBounds, stackOffset: stackIdx)
            if itemRect.contains(point) { return idx }
        }
    }
    // ... 回退到内容流命中 ...
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: draw(_ rect:)
// 作用：
//  1) 内容流中跳过堆叠项；
//  2) 顶部依序绘制 pinnedTopIndices；
//  3) 兼容绘制单锚贴边；
//  4) 高亮覆盖优先使用堆叠矩形。
override func draw(_ rect: CGRect) {
    // ...
    // 跳过：if pinnedTopIndices.contains(originalIndex) { continue }

    // 顶部堆叠绘制
    if !pinnedTopIndices.isEmpty {
        for (stackIdx, idx) in pinnedTopIndices.enumerated() {
            let pinnedRect = anchoredPinnedRect(in: drawingBounds, stackOffset: stackIdx)
            EventEntity.draw(record: records[idx], in: pinnedRect, context: context)
            // 画绿圈与红圈 ...
        }
    }

    // 单锚贴边（若未包含在堆叠中）...
    // 高亮（蓝/黄/浅红）优先堆叠矩形 ...
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: touchesBegan(_:with:)
// 作用：红圈点击 → 多选切换 + 栈入/出；随后由栈驱动堆叠更新
if let redIndex = checkRedCircleTap(at: touchLocation) {
    if selectedIndices.contains(redIndex) {
        selectedIndices.remove(redIndex)
        popSelected(redIndex)
    } else {
        selectedIndices.insert(redIndex)
        pushSelected(redIndex)
    }
    // 吃掉本次触摸，避免滚动 ...
}
```

---

## 后续可选优化
- 仅越过顶部才堆叠：将 `computePinnedTopCandidates()` 的判定改为 `itemMaxY < topY`。
- 堆叠上限/滚动：当堆叠过多时，限制最大数量或引入堆叠区自身滚动。
- 去抖动：加入阈值迟滞，避免边界附近抖动。


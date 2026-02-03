20260203_204133_EventList_泳道线左移_替代卡片右推_以及laneGapW捕获编译错误修复

## 背景现象
- 缩放到泳道线出现（`zoomScale < 0.999`）时，**每行卡片矩形的左边会整体往右推一下**（视觉跳变）。
- 随后实施“泳道线左移”方案过程中，出现编译错误：`Closure captures 'laneGapW' before it is declared`。

## 目标
- **卡片不再整体右推**（消除跳变）。
- **泳道线左移**以保持 lane→card 仍有约 10px 的视觉间距（屏幕像素语义）。
- 修复 `laneGapW` 捕获导致的编译错误。

## 修改范围（文件）
- `Thread_Ver_0/EventMap/EventList.swift`

---

## 1) 解决方案实施：把“lane→card gap”从卡片布局中移除，改为泳道线左移

### 修改前：卡片 x 会叠加 `laneToCardGapWorld()`，导致缩小模式下整体右移

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: indentWorld(for:)   (iOS: EventListDrawView)
// Before: 缩小模式下 laneToCardGapWorld()≈10px（屏幕语义）会被加进 dx，导致所有卡片整体右推
private func indentWorld(for recordIndex: Int) -> CGFloat {
    let perLevel = indentWorldPerLevel()
    if perLevel <= 0.0001 { return 0 }
    let level = levelByRecordIndex[recordIndex] ?? 0
    // 语义：泳道竖线是 thread 的左侧起点；卡片在其右侧保持固定 gap
    return CGFloat(level) * perLevel + laneToCardGapWorld()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: contentRectForRecordIndex(_:in:offset:)
// Before: 卡片矩形 x = 12 + indentWorld(...)，因此 indentWorld 里包含的 gap 会体现为整体右推
let dx = indentWorld(for: recordIndex)
return CGRect(
    x: drawingBounds.minX + 12 + dx,
    y: itemMinY,
    width: drawingBounds.width - 24,
    height: EventEntity.itemHeight
)
```

### 修改后：卡片只做 level 缩进；lane→card gap 通过“泳道线左移”实现

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: indentWorld(for:)   (iOS: EventListDrawView)
// After: 卡片位置不再叠加 lane→card gap，避免缩小模式下卡片整体右推跳变
private func indentWorld(for recordIndex: Int) -> CGFloat {
    let perLevel = indentWorldPerLevel()
    if perLevel <= 0.0001 { return 0 }
    let level = levelByRecordIndex[recordIndex] ?? 0
    // 语义：卡片位置只由 level 缩进决定；lane→card 的 gap 通过“泳道线左移”实现（见 draw(_:) laneX）
    return CGFloat(level) * perLevel
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_:)  (iOS: EventListDrawView, 泳道绘制区 laneX(for:))
// After: laneX 向左偏移 laneToCardGapWorld()，从而保持 lane→card 仍有固定间距，但卡片不动
func laneX(for threadUUID: String) -> CGFloat? {
    guard let lvl = levelByThreadUUID[threadUUID] else { return nil }
    // 语义：lane→card gap 通过“泳道线左移”实现，卡片不再整体右推
    let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - laneToCardGapWorld()
    return max(drawingBounds.minX + minVisibleMarginW, raw)
}
```

> macOS 端 `EventListDrawViewMac` 的 `indentWorld(for:)` 与 `laneX(for:)` 同步做了相同调整，保持两端一致。

### 同步调整：`contentWorldWidth()` 不再包含 lane→card gap
因为 gap 不再占用卡片内容宽度，所以 `contentWorldWidth()` 也去掉了 `laneToCardGapWorld()`，避免 X clamp 的可滚动范围被无意义放大。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: contentWorldWidth()  (iOS: EventListDrawView)
// After: content 宽度只由层级缩进决定；lane→card gap 不占用 content 宽度
private func contentWorldWidth() -> CGFloat {
    let viewportW = viewportScreenSize().width
    guard viewportW > 0 else { return viewportW }
    let maxLevel = levelByRecordIndex.values.max() ?? 0
    let perLevel = indentWorldPerLevel()
    if perLevel <= 0.0001 { return viewportW }
    return viewportW + CGFloat(maxLevel) * perLevel
}
```

---

## 2) 编译错误修复：移除对外层 `laneGapW` 的捕获，改为直接调用函数

### 错误现象
编译报错：`Closure captures 'laneGapW' before it is declared`（发生在 `laneX(for:)` 附近）。

### 修复方式
不让 `laneX(for:)` 捕获外层临时变量，而是在计算 `raw` 时直接调用 `laneToCardGapWorld()`，从根因上避免捕获/声明顺序问题（iOS/macOS 两处都一致处理）。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_:) 里的 laneX(for:)（iOS + macOS）
// Fix: 去掉对外层 laneGapW 的捕获，直接调用 laneToCardGapWorld()
func laneX(for threadUUID: String) -> CGFloat? {
    guard let lvl = levelByThreadUUID[threadUUID] else { return nil }
    let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - laneToCardGapWorld()
    return max(drawingBounds.minX + minVisibleMarginW, raw)
}
```

---

## 结果（预期）
- 泳道线出现/消失时，卡片矩形不再出现“整体右推一下”的跳变。\n
- lane→card 仍保持约 10px 的视觉间距（通过泳道线左移实现）。\n
- `laneGapW` 捕获顺序导致的编译错误被修复。


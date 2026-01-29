20260129_204910

## 背景 / 需求

在缩放 **< 100%**（开始缩进 + 显示 thread 泳道连接线）时，你提出新的语义：

- **泳道那根竖线**就是“当前 thread 的左侧起点”
- 卡片（矩形）应当从这根竖线的右侧开始排布（**宽度不变**），并留出固定间距（短横线长度/视觉留白）

## 修改前（Before）

语义是“卡片自己缩进、泳道线单独计算”：

- **卡片**：`xCard = baseLeft + indentWorld(level)`
- **泳道竖线**：`xLane = baseLeft + level*indentPerLevel - inset`

问题：

- 当 `level = 0` 时，`xLane = baseLeft - inset` 可能变成负数，被 `clip(to: drawingBounds)` 裁剪；导致最左 thread 的竖线/圆点不可见。
- 连接线横向短线端点与卡片之间的几何关系不够“必然”（线是线、卡片是卡片），无法保证“竖线就是 thread 的起点”。

## 修改后（After）

把语义改成“**卡片 x 从泳道竖线推导**”：

- **泳道竖线（thread 起点）**：`xLane = baseLeft + level*indentPerLevel`
- **卡片左边**：`xCard = xLane + laneToCardGap`
- **短横线**：从 `xLane` 画到 `xCard - smallGap`

并且 `laneToCardGap` 使用**屏幕像素语义**（px），换算到 world：`gapWorld = gapPx / zoomScale`，避免缩小时 gap 被几何缩小到看不见。

## 关键实现（代码块）

### iOS：把 `indentWorld(for:)` 改为“level*indentPerLevel + laneToCardGap”

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.indentWorld(for:)
// Change: card x is derived from lane (thread origin) + fixed gap
private func laneToCardGapWorld() -> CGFloat {
    let s = max(zoomScale, 0.0001)
    if s >= 0.999 { return 0 }
    let gapPx: CGFloat = 10
    return gapPx / s
}

private func indentWorld(for recordIndex: Int) -> CGFloat {
    let perLevel = indentWorldPerLevel()
    if perLevel <= 0.0001 { return 0 }
    let level = levelByRecordIndex[recordIndex] ?? 0
    return CGFloat(level) * perLevel + laneToCardGapWorld()
}
```

### iOS：同步更新横向画板宽度 `contentWorldWidth()`

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.contentWorldWidth()
// Change: include laneToCardGapWorld in total content width
private func contentWorldWidth() -> CGFloat {
    let viewportW = viewportScreenSize().width
    guard viewportW > 0 else { return viewportW }
    let maxLevel = levelByRecordIndex.values.max() ?? 0
    let perLevel = indentWorldPerLevel()
    if perLevel <= 0.0001 { return viewportW }
    return viewportW + CGFloat(maxLevel) * perLevel + laneToCardGapWorld()
}
```

### iOS：泳道 x 不再向左做 inset（竖线就是 thread 起点）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.draw(_:) -> laneX(for:)
// Change: laneX is the thread origin (no negative inset)
func laneX(for threadUUID: String) -> CGFloat? {
    guard let lvl = levelByThreadUUID[threadUUID] else { return nil }
    let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel
    return max(drawingBounds.minX + minVisibleMarginW, raw)
}
```

### macOS：同样将卡片 x 从泳道推导（与 iOS 一致）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.indentWorld(for:)
// Change: card x is derived from lane origin + fixed gap
private func laneToCardGapWorld() -> CGFloat {
    let s = max(zoomScale, 0.0001)
    if s >= 0.999 { return 0 }
    let gapPx: CGFloat = 10
    return gapPx / s
}

private func indentWorld(for recordIndex: Int) -> CGFloat {
    let perLevel = indentWorldPerLevel()
    if perLevel <= 0.0001 { return 0 }
    let level = levelByRecordIndex[recordIndex] ?? 0
    return CGFloat(level) * perLevel + laneToCardGapWorld()
}
```

## 行为变化总结

- **Before**：泳道线与卡片缩进是两套坐标，`level=0` 泳道可能被裁剪；竖线不必然是 thread 起点。
- **After**：竖线就是 thread 起点，卡片从竖线右侧固定 gap 开始；并同步更新画板宽度，保证横向可平移查看右侧内容。


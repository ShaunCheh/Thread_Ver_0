20260129_203800

## 需求变更

当缩放 **< 100%**（开始缩进）时，需要新增“连接线”来**串联同一个 thread 的 event**，效果类似：

- 左侧“泳道”：每个 thread 一条竖向主干线
- 每行：从泳道向右画短横线连接到该行卡片（矩形）
- 连接点 y：使用“左侧圆点中心”

并且你已确认：

- **多 refs = B**：一个 record 若 `threadRefs` 多个，只取 **主 thread** 画线
- **主 thread = 最近更新**：取 `threadRefs` 中“最近活动时间最大”的那个 thread
- **x 位置 = B（thread 泳道）**：线的 x 固定在 thread 的 `level` 对应轨道上（不是贴着卡片）

## 修改前（Before）

- iOS/macOS 都没有“thread 连接线”，缩放 < 100% 时只能看到卡片右移缩进，无法直观看出同一 thread 的串联关系。
- macOS 的绘制路径中，record 行的 `itemRect.x` **未应用** `indentWorld(for:)`，导致缩进语义在 macOS 端不完整（与 iOS 端不一致）。

## 修改后（After）

### 1) iOS：缩放 < 100% 时绘制 thread 泳道连接线

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **函数**：`EventListDrawView.draw(_:)`
- **说明**：在进入世界坐标变换（`scaleBy/translateBy`）之后、绘制卡片之前，先绘制连接线，确保线在卡片下方。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.draw(_:)
// Feature: Thread connector lanes (only when zoomScale < 1.0)
// Rule: mainThread = most recently updated among record.threadRefs
// Rule: x = lane (baseLeft + level * indentPerLevel - inset), y = lane node center
// Rule: draw vertical trunk linking same-thread nodes (top->bottom), then horizontal stub to card
// Note: use lineWidth in "screen px semantics" by dividing by zoomScale
//
// (实现已插入在 world transform 生效后、渲染卡片前)
```

### 2) macOS：同样新增 thread 连接线（缩放 < 100% 时）

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **函数**：`EventListDrawViewMac.draw(_:)`
- **说明**：与 iOS 同步，使用同一套 `indentWorldPerLevel()` + `levelByThreadUUID` 来计算泳道 x，并按 y 从上到下连接相邻节点。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.draw(_:)
// Feature: Thread connector lanes (only when zoomScale < 1.0)
// Behavior: vertical trunk + horizontal stub + lane node dot
```

### 3) macOS：修复 record 行未应用缩进（indentWorld）

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **函数**：`EventListDrawViewMac.draw(_:)`
- **修改**：构造 `itemRect` 时，针对 `.record(recordIndex)` 计算 `indentX = indentWorld(for: recordIndex)` 并加到 `x` 上。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.draw(_:)
// Fix: apply indentWorld(for:) to record items
let indentX: CGFloat = {
    if case .record(let recordIndex) = item { return indentWorld(for: recordIndex) }
    return 0
}()
let itemRect = CGRect(
    x: drawingBounds.minX + 12 + indentX,
    y: itemMinY,
    width: drawingBounds.width - 24,
    height: displayItemHeight(item)
)
```

## 关键策略（实现口径）

- **仅在缩放 < 100% 时显示**：`zoomScale < 0.999` 且 `indentWorldPerLevel() > 0`
- **主 thread 选择**：在 `record.threadRefs` 中取 `lastActivityByThreadUUID[uuid]` 最大者（并做 tie-break）
- **几何一致性**：全部在 world 坐标中绘制，且线宽/节点半径按 `1/zoomScale` 转为“屏幕像素语义”，避免缩小时线细到不可见


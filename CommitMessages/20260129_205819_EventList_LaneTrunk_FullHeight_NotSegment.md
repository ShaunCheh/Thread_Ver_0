20260129_205819

## 需求

每个 Thread 的竖向泳道线应当“贯穿上下”，而不是只在同一 thread 的相邻事件之间出现一段分段线。

## 修改前（Before）

竖线是“分段连接”：

- 对同一个 thread，把本次节点 y 与上一次节点 y 用一段竖线连起来
- 当某个 thread 的事件分布稀疏时，视觉上就会出现“只画一段/断断续续”的竖线

## 修改后（After）

竖线改为“贯穿整个内容高度”的主干线：

- 对每个 thread（按 `levelByThreadUUID`），在该 thread 的泳道 x 上画一根从 `y=0` 到 `y=cachedTotalHeight` 的竖线
- 节点圆点与横向短线仍按每条 record 绘制，用于把卡片“挂”到泳道上

这样滚动/缩放时，竖线在视口内始终表现为“贯穿上下”。

## 关键实现（代码块）

### iOS：`EventListDrawView.draw(_:)` 里绘制“贯穿高度”的泳道主干线

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.draw(_:)
// Change: draw lane trunk from y=0 to y=cachedTotalHeight (full height),
//         instead of linking adjacent nodes (segmented)
let lanePairs = levelByThreadUUID
    .sorted { $0.value < $1.value } // 按 level 从左到右
for (uuid, _) in lanePairs {
    guard let lx = laneX(for: uuid) else { continue }
    context.beginPath()
    context.move(to: CGPoint(x: lx, y: 0))
    context.addLine(to: CGPoint(x: lx, y: cachedTotalHeight))
    context.strokePath()
}
```

### iOS：节点/横向短线只负责“挂载卡片”，不再承担竖线分段连接

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.draw(_:)
// Change: keep node + horizontal stub only; remove lastYByThread segmented trunk logic
nodes.sort { $0.nodeCenter.y < $1.nodeCenter.y }
for n in nodes {
    let endX = n.rectMinX - horizontalGapW
    context.beginPath()
    context.move(to: n.nodeCenter)
    context.addLine(to: CGPoint(x: endX, y: n.nodeCenter.y))
    context.strokePath()
}
```

### macOS：`EventListDrawViewMac.draw(_:)` 同步实现“贯穿高度”的泳道主干线

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.draw(_:)
// Change: draw lane trunk full height for every thread lane
let lanePairs = levelByThreadUUID
    .sorted { $0.value < $1.value }
for (uuid, _) in lanePairs {
    guard let lx = laneX(for: uuid) else { continue }
    context.beginPath()
    context.move(to: CGPoint(x: lx, y: 0))
    context.addLine(to: CGPoint(x: lx, y: cachedTotalHeight))
    context.strokePath()
}
```

## 行为变化总结

- **Before**：竖线只在相邻事件之间出现，thread 事件稀疏时看起来“只画一段/不贯穿”。
- **After**：每个 thread 的泳道竖线贯穿整个内容高度；节点与横向短线负责连接到卡片。


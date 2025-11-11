# iOS 列表：被点中行的边缘固定（Anchor Pinning）

- 时间: 2025-11-11 16:35:19
- 目标平台: iOS（自绘视图 EventListDrawView）
- 文件: `Thread_Ver_0/EventMap/EventList.swift`

## 背景
当某一行的绿色圆圈被 touchA 按住时，另一个触摸 touchB 滚动列表：
- 列表向下滚动（内容上移）时，该行即将离开可见区域顶部，则固定在顶部边缘；
- 列表向上滚动（内容下移）时，该行即将离开可见区域底部，则固定在底部边缘；
- 当该行重新处于可见区域内部时，解除固定，继续随内容移动。

## 变更摘要
- 新增锚定状态：`anchoredIndex`（被操作行索引）、`anchoredEdge`（顶部/底部/无）。
- 在滚动时判定锚定行与边缘关系，决定是否固定到上/下边缘。
- 主绘制循环中跳过被固定行的“内容内”绘制，改为在裁剪区域上层“悬浮”绘制一次。
- 圆圈连线的起点在被固定时改为使用悬浮位置，避免连线错位。
- 触摸开始时设定锚定行；触摸结束/取消时在仍有其他圆圈触摸时切换锚定，否则清除。

## 关键代码片段

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: class EventListDrawView (iOS 自绘列表)
// Purpose: 定义锚定状态及边缘常量
class EventListDrawView: UIView {
    // MARK: - Anchoring state (iOS)
    private enum AnchorEdge { case none, top, bottom }
    private var anchoredIndex: Int? = nil       // 被锚定的行（records 索引）
    private var anchoredEdge: AnchorEdge = .none
    private let edgePadding: CGFloat = 12       // 与现有顶部/底部内边距一致
    // ...
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: ScrollResponder.handleMove(touch:in:)
// Purpose: 滚动后更新锚定行的边缘固定状态
class ScrollResponder: TouchResponder {
    func handleMove(touch: UITouch, in view: UIView) {
        guard let scrollView = scrollView else { return }
        let currentY = touch.location(in: view).y
        let deltaY = currentY - lastY
        if deltaY == 0 { return }

        let oldOffset = scrollView.contentOffset
        scrollView.contentOffset -= deltaY * scrollView.scrollMultiplier
        let newOffset = scrollView.contentOffset

        // 关键：根据滚动后的偏移，判定是否固定到上/下边缘
        scrollView.updateAnchorPinning(oldOffset: oldOffset, newOffset: newOffset)

        lastY = currentY
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateAnchorPinning(oldOffset:newOffset:)
// Purpose: 依据最新 contentOffset 计算锚定行位置，决定固定到顶部/底部或不固定
fileprivate func updateAnchorPinning(oldOffset: CGFloat, newOffset: CGFloat) {
    guard let aIndex = anchoredIndex else {
        anchoredEdge = .none
        return
    }

    let drawingHeight = customHeight ?? bounds.height
    let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: drawingHeight)

    // 计算该行在内容内的位置（倒序布局）
    let reversedIndex = records.count - 1 - aIndex
    let itemMinY = drawingBounds.minY + edgePadding - newOffset + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
    let itemMaxY = itemMinY + EventEntity.itemHeight

    // 触及边缘（含内边距）即固定；处于中间则不固定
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

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: anchoredPinnedRect(in:)
// Purpose: 计算锚定行在固定状态下（顶部或底部）的悬浮绘制区域
private func anchoredPinnedRect(in drawingBounds: CGRect) -> CGRect {
    let pinnedMinY: CGFloat
    switch anchoredEdge {
    case .top:
        pinnedMinY = drawingBounds.minY + edgePadding
    case .bottom:
        pinnedMinY = drawingBounds.maxY - edgePadding - EventEntity.itemHeight
    case .none:
        pinnedMinY = drawingBounds.minY + edgePadding
    }
    return CGRect(
        x: drawingBounds.minX + 12,
        y: pinnedMinY,
        width: drawingBounds.width - 24,
        height: EventEntity.itemHeight
    )
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
// Purpose: 跳过锚定行在内容中的常规绘制，转而在顶部/底部“悬浮”绘制一次
override func draw(_ rect: CGRect) {
    guard let context = UIGraphicsGetCurrentContext() else { return }
    let drawingBounds = CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: customHeight ?? bounds.height)
    context.saveGState()
    context.clip(to: drawingBounds)

    var yOffset: CGFloat = edgePadding - contentOffset
    for (index, record) in records.reversed().enumerated() {
        let itemRect = CGRect(x: drawingBounds.minX + 12,
                              y: drawingBounds.minY + yOffset,
                              width: drawingBounds.width - 24,
                              height: EventEntity.itemHeight)

        // 如果是被固定的锚定行，跳过随内容绘制（稍后悬浮绘制）
        let originalIndex = records.count - 1 - index
        if let aIndex = anchoredIndex, aIndex == originalIndex, anchoredEdge != .none {
            yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
            continue
        }

        // 可见区域内则常规绘制（含右侧绿色圆圈）
        if itemRect.maxY >= drawingBounds.minY && itemRect.minY <= drawingBounds.maxY {
            EventEntity.draw(record: record, in: itemRect, context: context)
            let circleRadius: CGFloat = 12
            let circleCenterX = itemRect.maxX - circleRadius - 8
            let circleCenterY = itemRect.midY
            let circleRect = CGRect(x: circleCenterX - circleRadius,
                                    y: circleCenterY - circleRadius,
                                    width: circleRadius * 2,
                                    height: circleRadius * 2)
            context.setFillColor(UIColor.green.cgColor)
            context.fillEllipse(in: circleRect)
        }

        yOffset += EventEntity.itemHeight + EventEntity.itemSpacing
    }

    // 悬浮绘制被固定的锚定行（含右侧绿色圆圈）
    if let aIndex = anchoredIndex, anchoredEdge != .none, aIndex >= 0, aIndex < records.count {
        let pinnedRect = anchoredPinnedRect(in: drawingBounds)
        let record = records[aIndex]
        EventEntity.draw(record: record, in: pinnedRect, context: context)
        let circleRadius: CGFloat = 12
        let circleCenterX = pinnedRect.maxX - circleRadius - 8
        let circleCenterY = pinnedRect.midY
        let circleRect = CGRect(x: circleCenterX - circleRadius,
                                y: circleCenterY - circleRadius,
                                width: circleRadius * 2,
                                height: circleRadius * 2)
        context.setFillColor(UIColor.green.cgColor)
        context.fillEllipse(in: circleRect)
    }

    context.restoreGState()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: circleCenter(for:in:)
// Purpose: 当锚定行被固定时，连线的圆心改为使用悬浮位置，避免连线错位
private func circleCenter(for index: Int, in drawingBounds: CGRect) -> CGPoint? {
    guard index >= 0 && index < records.count else { return nil }
    if let aIndex = anchoredIndex, aIndex == index, anchoredEdge != .none {
        let pinnedRect = anchoredPinnedRect(in: drawingBounds)
        let r: CGFloat = 12
        return CGPoint(x: pinnedRect.maxX - r - 8, y: pinnedRect.midY)
    }
    // 默认（未固定）按内容偏移计算
    let reversedIndex = records.count - 1 - index
    let baseY = drawingBounds.minY + edgePadding - contentOffset
    let yOffset = baseY + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
    let itemRect = CGRect(x: drawingBounds.minX + 12,
                          y: yOffset,
                          width: drawingBounds.width - 24,
                          height: EventEntity.itemHeight)
    let r: CGFloat = 12
    return CGPoint(x: itemRect.maxX - r - 8, y: itemRect.midY)
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesBegan(_:with:)
// Purpose: 首次按住绿色圆圈时，设定锚定行；连线状态用于可视化反馈
override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        let pt = touch.location(in: self)
        if let tappedIndex = checkCircleTap(at: pt) {
            // 创建圆圈响应者并记录连线
            let record = records[tappedIndex]
            let responder = CircleResponder(circleIndex: tappedIndex, record: record, initialLocation: pt)
            touchResponders[touch] = responder
            createLineState(for: touch, circleIndex: tappedIndex, point: pt)

            // 关键：设定锚定行（若此前未锚定）
            if anchoredIndex == nil {
                anchoredIndex = tappedIndex
                anchoredEdge = .none
                setNeedsDisplay()
            }
        }
        // 其他分支省略...
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesEnded(_:with:) / touchesCancelled(_:with:)
// Purpose: 当前锚定的圆圈触摸结束/取消时，若仍有其他圆圈按住则切换锚定，否则清除锚定
override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        guard let responder = touchResponders[touch] else { continue }
        if let circleResponder = responder as? CircleResponder,
           let aIndex = anchoredIndex,
           circleResponder.circleIndex == aIndex {
            if let another = touchResponders.values.compactMap({ $0 as? CircleResponder }).first {
                anchoredIndex = another.circleIndex
                anchoredEdge = .none
            } else {
                anchoredIndex = nil
                anchoredEdge = .none
            }
            setNeedsDisplay()
        }
        // 清理触摸状态省略...
    }
}
```

## 手动验证
- 手指A按住任一行右侧绿色圆圈；
- 手指B向上/向下滚动：观察该行在接近离开可见区时，分别固定到顶部/底部；
- 反向滚动使其回到可见区中部后，固定状态自动解除；
- 若同时按住多个圆圈，抬起当前锚定的圆圈后，会自动切换到另一被按住的圆圈作为锚定行。

## 影响范围
- 仅 iOS 自绘列表（`EventListDrawView`）。macOS 版本暂未引入同样的锚定逻辑。

## 后续工作
- 如需 macOS 也具备同样的边缘固定能力，可在 `EventListDrawViewMac` 中复制同等状态与绘制流程。


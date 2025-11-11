# 圆圈-触摸连线实现记录

## 概述
- 在用户手指点击绿色圆圈时，动态绘制一条虚线连接“被锁定的绿色圆圈中心”和“当前触摸点”。
- 当另一只手指滚动列表或该手指移动时，连线位置随内容滚动与触点移动实时更新。

---

## 关键数据结构与状态
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListDrawView – 连线状态模型
private struct CircleLineState {
    let circleIndex: Int     // 锁定的记录索引（索引锁定，随滚动不变）
    var touchPoint: CGPoint  // 最新的触摸点（视图坐标系）
}

// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListDrawView – 活跃状态表
private var touchResponders: [UITouch: TouchResponder] = [:]        // 既有：每个触摸点的响应者
private var circleLineStates: [UITouch: CircleLineState] = [:]      // 新增：圆圈连线的状态
```

---

## 触摸生命周期集成
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: touchesBegan(_:with:) – 在圆圈触摸开始时创建连线状态
override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        let touchLocation = touch.location(in: self)
        if let tappedIndex = checkCircleTap(at: touchLocation) {
            // 创建 CircleResponder（既有）
            let record = records[tappedIndex]
            let responder = CircleResponder(circleIndex: tappedIndex, record: record, initialLocation: touchLocation)
            touchResponders[touch] = responder
            // 创建连线状态（新增）
            createLineState(for: touch, circleIndex: tappedIndex, point: touchLocation)
        } else {
            // ...创建 ScrollResponder（保持不变）
        }
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: touchesMoved(_:with:) – 圆圈触摸移动时更新连线端点
override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    var hasHandledScroll = false  // 仍采用“首个可滚动触点”策略
    for touch in touches {
        guard let responder = touchResponders[touch] else { continue }
        if let scrollResponder = responder as? ScrollResponder {
            if hasHandledScroll { scrollResponder.synchronizePosition(with: touch, in: self) }
            else { scrollResponder.handleMove(touch: touch, in: self); hasHandledScroll = true }
        } else {
            responder.handleMove(touch: touch, in: self)  // 保持原有圆圈日志
            updateLineState(for: touch, point: touch.location(in: self))  // 同步连线触点
        }
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: touchesEnded(_:with:), touchesCancelled(_:with:) – 结束/取消时移除连线
override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        guard let responder = touchResponders[touch] else { continue }
        responder.handleEnd(touch: touch)
        if responder is CircleResponder { removeLineState(for: touch) }
        touchResponders.removeValue(forKey: touch)
    }
}

override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        guard let responder = touchResponders[touch] else { continue }
        responder.handleCancel(touch: touch)
        if responder is CircleResponder { removeLineState(for: touch) }
        touchResponders.removeValue(forKey: touch)
    }
}
```

---

## 绘制逻辑
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: circleCenter(for:in:) – 根据索引+contentOffset 计算绿色圆圈中心
private func circleCenter(for index: Int, in drawingBounds: CGRect) -> CGPoint? {
    guard index >= 0 && index < records.count else { return nil }
    let reversedIndex = records.count - 1 - index
    let baseY = drawingBounds.minY + 12 - contentOffset
    let yOffset = baseY + CGFloat(reversedIndex) * (EventEntity.itemHeight + EventEntity.itemSpacing)
    let itemRect = CGRect(
        x: drawingBounds.minX + 12,
        y: yOffset,
        width: drawingBounds.width - 24,
        height: EventEntity.itemHeight
    )
    let circleRadius: CGFloat = 12
    return CGPoint(x: itemRect.maxX - circleRadius - 8, y: itemRect.midY)
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: draw(_:) – 绘制记录与绿色圆圈后，渲染触摸连线
override func draw(_ rect: CGRect) {
    guard let context = UIGraphicsGetCurrentContext() else { return }
    // ...现有的记录与绿色圆圈绘制...

    // 1) 逐条渲染连线，起点为圆圈中心，终点为最新 touch 点
    if !circleLineStates.isEmpty {
        context.saveGState()
        context.setLineWidth(2)
        context.setLineDash(phase: 0, lengths: [4, 3])  // 使用虚线以减少视觉干扰
        context.setStrokeColor(UIColor.systemGreen.withAlphaComponent(0.7).cgColor)
        for state in circleLineStates.values {
            if let center = circleCenter(for: state.circleIndex, in: CGRect(x: 0, y: 0, width: customWidth ?? bounds.width, height: customHeight ?? bounds.height)) {
                context.beginPath()
                context.move(to: center)
                context.addLine(to: state.touchPoint)
                context.strokePath()
            }
        }
        context.restoreGState()
    }
}
```

---

## 滚动联动与重绘
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Prop: contentOffset.didSet – 滚动发生时统一触发重绘，连线自动随圆心更新
var contentOffset: CGFloat = 0 {
    didSet {
        let maxOffset = max(0, calculateTotalHeight() - (customHeight ?? bounds.height))
        contentOffset = max(0, min(contentOffset, maxOffset))
        setNeedsDisplay()  // 触发重绘：circleCenter() 基于 contentOffset 重新计算
    }
}
```

---

## 多点触摸支持（先前已启用）
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: EventListViewiOS.makeUIView – 启用多点触摸，允许并发追踪多个触点
func makeUIView(context: Context) -> EventListDrawView {
    let view = EventListDrawView()
    // ...参数注入...
    view.isMultipleTouchEnabled = true  // 必须：多点触摸，支撑每指一条连线
    return view
}
```

---

## 说明与注意事项
- 索引锁定：连线锚点使用记录索引计算，滚动不影响锁定关系；圆圈移出可见区域时仍可渲染连线（如需可加可见性裁剪）。
- 性能：每帧绘制少量虚线，开销可忽略；通过合适的 `setNeedsDisplay()` 调用避免过度重绘。
- 手势策略：继续沿用“首个可滚动触点驱动列表”的策略，避免多指滚动相互干扰。

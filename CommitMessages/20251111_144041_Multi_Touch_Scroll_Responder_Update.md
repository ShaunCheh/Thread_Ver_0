# 20251111_144041 多点触摸滚动响应调整记录

## 变更摘要
- iOS 包装视图强制开启 `isMultipleTouchEnabled`，确保 UIKit 同时派发多个 `UITouch` 给响应者系统。
- `touchesMoved` 现在在全部触点锁定圆圈时输出“所有触摸点都锁定了圆圈”日志，方便区分非滚动原因。
- 采用“首个可滚动触点”策略：第一个 `ScrollResponder` 驱动 `contentOffset`，其余滚动触点仅同步位置，避免 jitter。

## 关键代码
```swift
// Thread_Ver_0/EventMap/EventList.swift – EventListViewiOS.makeUIView
func makeUIView(context: Context) -> EventListDrawView {
    let view = EventListDrawView()
    view.records = records
    view.customWidth = width
    view.customHeight = height
    view.showBorder = showBorder
    view.scrollMultiplier = scrollMultiplier
    view.isMultipleTouchEnabled = true  // 启用多点触摸以支持独立 TouchResponder
    view.backgroundColor = .clear
    return view
}
```

```swift
// Thread_Ver_0/EventMap/EventList.swift – EventListDrawView.touchesMoved
override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    if !touchResponders.isEmpty && !hasActiveScrollResponder {
        Debugger.log("📱 [滚动] 所有触摸点都锁定了圆圈，列表不滚动")  // 全锁定时输出设计要求的日志
    }

    var hasHandledScroll = false

    for touch in touches {
        guard let responder = touchResponders[touch] else {
            Debugger.error("⚠️ [触摸移动] Touch ID: \(touch.hashValue) 没有对应的响应者")
            continue
        }

        if let scrollResponder = responder as? ScrollResponder {
            if hasHandledScroll {
                scrollResponder.synchronizePosition(with: touch, in: self)  // 次要滚动触点仅同步位置，防止跳变
            } else {
                scrollResponder.handleMove(touch: touch, in: self)  // 仅首个滚动触点驱动 contentOffset
                hasHandledScroll = true
            }
        } else {
            responder.handleMove(touch: touch, in: self)  // 圆圈触点继续锁定原索引响应
        }
    }
}
```

## 备注
- 逻辑符合 `CommitMessages/20251111_085351_Multi_Touch_Circle_Interaction_Design.md` 中策略 A 的“单触点滚动”要求。
- 尚未运行自动化测试；建议在设备或模拟器上进行多指交互验证。

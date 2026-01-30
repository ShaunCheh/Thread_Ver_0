20260130_182855_EventListHudBar_HUD横向滚动_只能移动一小段_根因与修复

## 背景 / 目标
顶部栏目（`EventListHudBar`）内容溢出时，按设计应当**不缩放**（`enableScaleDown=false`），而是通过**栏内横向拖动**来滚动展示溢出的按钮/下拉框内容。

## 现象（问题描述）
用户反馈：**顶部栏横向滚动只能跟随手指移动一小段**，随后不再跟随。

同时控制台出现大量日志（“列表不滚动”）：

```text
# Source: Console log (user-provided)
🔍 [EventList.swift:2328] touchesBegan(_:with:) - 👆 当前活跃触摸点数: 1
🔍 [EventList.swift:2331] touchesBegan(_:with:) - 👆    → 圆圈响应者: 0个
🔍 [EventList.swift:2332] touchesBegan(_:with:) - 👆    → 滚动响应者: 0个
🔍 [EventList.swift:2338] touchesMoved(_:with:) - 📱 [滚动] 所有触摸点都锁定了圆圈，列表不滚动
...（重复多次）...
🔍 [EventList.swift:2559] touchesEnded(_:with:) - 👆 所有触摸点已结束
```

## 诊断日志（为定位“只能移动一小段”新增）
为区分“可滚动总量太小” vs “滚动更新逻辑被中断”，添加两类诊断日志：

- **HUD 内容可滚动总量**（计算 `maxScrollX`）

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// Function: EventListHudBar.draw(context:input:)
// Purpose: 诊断 HUD 内容宽度与可滚动范围
Debugger.log(
    "🧭 HudBarScrollMetrics | barW=... contentW=... maxScrollX=... | enableScaleDown=... overflow=... scrollX(in)=..."
)
```

- **HUD 手势滚动过程**（输出 `dx/dy` 与 `scrollX/max`）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesMoved(_:with:)  (iOS)
// Purpose: 诊断 HUD 横向滚动更新是否持续
Debugger.log(
    "🧭 HudScroll(iOS) | dx=... dy=... | beginX=... -> scrollX=... / max=..."
)
```

## 根因（为什么“只能移动一小段”）
**根因是 HUD 横向滚动更新逻辑被 `hudPressedBeginHit` 的 guard 卡死**。

原实现中，HUD 的“按下/滑出取消/抬手触发”与“横向滚动”共用 `hudPressedBeginHit` 作为“是否在 HUD 交互路径中”的 gate：

- `touchesMoved` 里 HUD 分支写成：
  - **必须 `hudPressedBeginHit != nil` 才进入 HUD 分支处理**；
  - 但当检测到横向拖动进入滚动模式时，又把 `hudPressedBeginHit = nil`（用于取消点击）。

结果：
- **进入横向滚动的那一刻**，会先更新一小段 `hudContentScrollX`；
- **下一次 `touchesMoved`** 开始，由于 `hudPressedBeginHit` 已经被置为 `nil`，HUD 分支不再执行，滚动更新被中断；
- 看起来就像“只能跟随手指移动一小段”。

另外，日志里反复出现：

```text
# Source: Thread_Ver_0/EventMap/EventList.swift (iOS)
📱 [滚动] 所有触摸点都锁定了圆圈，列表不滚动
```

这是一个**“没有 ScrollResponder”的调试输出**，并不等价于真的“锁定了圆圈”。在 HUD 交互被 `HudTapResponder` 吞掉时，也会触发这条日志（容易误导）。

## 修复方案（不做最小修补，从根因拆分 gate）
核心思路：**把“HUD 横向滚动的生命周期 gate”从 `hudPressedBeginHit` 解耦出来**，让滚动更新不依赖它；同时避免空白区拖动无法进入滚动。

### 修复点 A：允许“按在栏目空白处”也能进入横向滚动
当按在栏内但未命中具体控件（hit=`.none`）时：
- 仍然标记 `hudPressedBeginHit = .none` 作为“栏内交互占用”
- 但 `hudPressedHit` 仍为 `nil`（不显示按下态）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesBegan(_:with:)
// Before: hudPressedBeginHit = (hit == .none ? nil : hit)
// After:  按在栏内空白处也进入 HUD 追踪（beginHit = .none）
hudPressedBeginHit = insideBar ? hit : nil
hudPressedHit = (hit == .none ? nil : hit)
```

macOS 同步修改：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.mouseDown(with:)
hudPressedBeginHit = insideBar ? hit : nil
hudPressedHit = (hit == .none ? nil : hit)
```

### 修复点 B：横向滚动更新不再依赖 beginHit（避免被置空后中断）
将 `touchesMoved` 的 HUD 处理从：
- `if pressedTouch && touches.contains && let beginHit = hudPressedBeginHit { ... }`
改为：
- `if pressedTouch && touches.contains { ... }`（只要是当前 HUD pressed touch 就处理滚动）

并且进入滚动模式时：
- **不再清空 `hudPressedBeginHit`**（否则会切断后续 moved）
- 只清 `hudPressedHit=nil`（视觉上取消按下态，且滚动优先不触发点击）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesMoved(_:with:)
// After: HUD 横向滚动不再依赖 beginHit gate；进入滚动只取消 pressed 高亮
if let pressedTouch = hudPressedTouch, touches.contains(pressedTouch) {
    let dx = p.x - hudScrollBeginPoint.x
    let dy = p.y - hudScrollBeginPoint.y
    if !hudIsScrollingX && abs(dx) > 6 && abs(dx) > abs(dy) && hudBar.layout.maxScrollX > 0 {
        hudIsScrollingX = true
        hudPressedHit = nil
        setNeedsDisplay()
    }
    if hudIsScrollingX {
        // 更新 hudContentScrollX（不会再被 beginHit 置空中断）
    } else {
        // 仅当 beginHit 是具体控件（非 .none）时做“滑出取消/滑回恢复”
        if let beginHit = hudPressedBeginHit, beginHit != .none {
            // ...
        }
    }
}
```

macOS 同步修改：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.mouseDragged(with:)
// After: 进入滚动不再清空 hudPressedBeginHit；仅在 beginHit != .none 时做 pressed 恢复/取消
if !hudIsScrollingX && abs(dx) > 6 && abs(dx) > abs(dy) && hudBar.layout.maxScrollX > 0 {
    hudIsScrollingX = true
    hudPressedHit = nil
    needsDisplay = true
}
if let beginHit = hudPressedBeginHit, beginHit != .none {
    // pressed 恢复/取消逻辑
}
```

## 修改前后对比（行为）
- **修改前**：
  - 横向滚动进入后会把 `hudPressedBeginHit=nil`；
  - 下一次 `touchesMoved` 进不去 HUD 分支，导致滚动只能更新一小段。
- **修改后**：
  - 横向滚动更新仅依赖 `hudPressedTouch`，不会被 beginHit 的置空中断；
  - 按在栏目空白处也能进入横向滚动；
  - 点击语义保持“按下高亮、抬手触发、滑出取消”，且滚动优先时不会误触按钮。

## 如何验证
1. 将顶部栏目内容调到溢出（出现 `maxScrollX > 0`）。
2. 在栏目内单指左右拖动。
3. 观察日志：
   - `🧭 HudBarScrollMetrics` 中 `maxScrollX` 应为正值；
   - `🧭 HudScroll(iOS)` 中 `scrollX` 应持续变化，并最终受 `max` 限制。


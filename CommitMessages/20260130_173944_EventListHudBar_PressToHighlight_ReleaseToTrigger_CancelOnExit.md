# 20260130_173944_EventListHudBar_PressToHighlight_ReleaseToTrigger_CancelOnExit

## 目标

将顶部栏目（Thread/Type/刷新/复位，以及 dropdown 选项）的交互从“按下即触发”改为更符合按钮语义的：

- **按下仅高亮（pressed）**
- **抬手仍在同一控件内才触发**
- **滑出控件区域取消（滑回恢复高亮）**
- **Thread/Type dropdown 同样遵循这套规则**

## 修改前：按下即触发（touchesBegan / mouseDown）

### iOS：touchesBegan 内直接执行 Action

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesBegan(_:with:)
// Before: HUD 命中后在 touchesBegan 立即执行 action（按下即触发）
let action = hudBar.hitTest(point: p, input: hudInput)
guard action != .none else { continue }
switch action {
case .reset:
    setCameraFromExternal(.default, animated: false)
case .refresh:
    onRefreshRequested?()
case .toggleThreadDropdown:
    hudBar.state.dropdown = (hudBar.state.dropdown == .thread) ? .none : .thread
// ...
default:
    break
}
```

### macOS：mouseDown 内直接执行 Action

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.mouseDown(with:)
// Before: HUD 命中后在 mouseDown 立即执行 action（按下即触发）
let action = hudBar.hitTest(point: clickLocation, input: hudInput)
if action != .none {
    switch action {
    case .reset:
        setCameraFromExternal(.default, animated: false)
    case .refresh:
        onRefreshRequested?()
    // ...
    default: break
    }
    return
}
```

## 修改后：按下高亮、抬手触发、滑出取消（iOS/macOS 一致）

### 1) HUD 增加 Hit（命中目标）与 pressedHit（按下态）

将“命中目标 Hit”与“执行动作 Action”解耦：

- `hitTarget(point:input:) -> Hit`：只返回命中目标，不执行动作
- `action(for:hit:input:) -> Action`：抬手时才映射到 Action
- `Input.pressedHit`：由宿主传入，用于绘制按下高亮

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// After: Hit + pressedHit + action mapping
enum Hit { case none, refresh, reset, threadToggle, typeToggle, closeDropdownOutside, threadPageUp, threadPageDown, threadSelect(String?), typeSelect(Record.RecordType?) }

func hitTarget(point: CGPoint, input: Input) -> Hit { /* ... */ }
func action(for hit: Hit, input: Input) -> Action { /* ... */ }
```

### 2) iOS：touchesBegan 只记录 pressed，touchesEnded 才触发

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesBegan(_:with:)
// After: 按下只记录 hudPressedBeginHit/hudPressedHit，不执行 action
let hit = hudBar.hitTarget(point: p, input: hudInput)
if hit != .none {
    hudPressedTouch = touch
    hudPressedBeginHit = hit
    hudPressedHit = hit  // 用于绘制按下高亮
    setNeedsDisplay()
    // 吞掉触点，避免滚动等其它命中
    touchResponders[touch] = HudTapResponder()
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesMoved(_:with:)
// After: 滑出取消高亮，滑回恢复
let currentHit = hudBar.hitTarget(point: p, input: hudInput)
hudPressedHit = (currentHit == hudPressedBeginHit) ? hudPressedBeginHit : nil
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesEnded(_:with:)
// After: 抬手仍在同一 Hit 内才执行 action
if endHit == hudPressedBeginHit {
    let action = hudBar.action(for: hudPressedBeginHit, input: hudInput)
    // switch action 执行（reset/refresh/toggle/select/page...）
}
// 清理 pressed 状态
hudPressedTouch = nil
hudPressedBeginHit = nil
hudPressedHit = nil
```

### 3) macOS：mouseDown 只记录 pressed，mouseUp 才触发

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.mouseDown(with:)
// After: 只记录 pressed，不执行 action
let hit = hudBar.hitTarget(point: clickLocation, input: hudInput)
if hit != .none {
    hudPressedBeginHit = hit
    hudPressedHit = hit
    needsDisplay = true
    return
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.mouseUp(with:)
// After: 抬手仍在同一 Hit 内才执行 action，并清理 pressed
if endHit == hudPressedBeginHit {
    let action = hudBar.action(for: beginHit, input: hudInput)
    // switch action 执行（reset/refresh/toggle/select/page...）
}
hudPressedBeginHit = nil
hudPressedHit = nil
needsDisplay = true
```

### 4) dropdown 行也有 pressed 高亮，并遵循抬手触发

在 `EventListHudBar.draw(...)` 绘制 dropdown 时，会根据 `input.pressedHit` 给命中的 row 画高亮背景；选中/翻页等都只在抬手阶段触发（宿主通过 endHit==beginHit 判断）。

## 结果

- 顶部栏目按钮不再“手指一按就触发”，而是“按下高亮、抬手触发、滑出取消”。\n+- Thread/Type dropdown 也遵循同一交互规则，避免误触。\n+- iOS/macOS 行为统一。\n+

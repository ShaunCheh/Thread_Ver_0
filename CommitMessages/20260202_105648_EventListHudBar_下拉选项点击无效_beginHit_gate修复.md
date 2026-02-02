20260202_105648_EventListHudBar_下拉选项点击无效_beginHit_gate修复

## 问题现象
Thread / Type 下拉选项框已经弹出后：
- 点击下拉框内部的某一项（例如某个 thread、某个 type、或“全部”）
- **没有任何反应**，当前 thread/type **不会切换**（筛选条件不生效）

## 根因定位
根因是 `EventList` 的 HUD“抬手触发”逻辑依赖 `hudPressedBeginHit` 作为 gate：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesEnded(_:with:)
// Purpose: HUD 抬手触发：只有 endHit == beginHit 才会执行 action
if let beginHit = hudPressedBeginHit, endHit == beginHit {
    let action = hudBar.action(for: beginHit, input: hudInput)
    // ... switch action: selectThread / selectType / ...
}
```

在此前为“栏目空白处也能横向滚动”做的改动里，`touchesBegan`（以及 macOS `mouseDown`）将 `hudPressedBeginHit` 设为了：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesBegan(_:with:)  (macOS 对应 mouseDown)
// Before: 仅以 insideBar 为条件写入 beginHit
hudPressedBeginHit = insideBar ? hit : nil
```

**关键点**：下拉选项框的区域通常在 `barRect` 外（`insideBar == false`），但 `hit` 可能是有效的（例如 `.threadSelect(...)` / `.typeSelect(...)`）。

因此当用户点击下拉选项时：
- `hit != .none` 但 `insideBar == false`
- `hudPressedBeginHit` 被写成 `nil`
- `touchesEnded` 无法满足 `beginHit` gate，导致 `.selectThread/.selectType` 永远不会触发

## 修复方案（修改后）
调整 `hudPressedBeginHit` 的语义，解耦 “是否在 barRect 内” 与 “是否命中具体控件”：

- **命中任何具体控件（包含 dropdown 选项）**：`beginHit = hit`（保证抬手能触发 action）
- **仅在栏目空白处**：`beginHit = .none`（用于进入横向滚动，但不显示 pressed）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesBegan(_:with:)
// After: beginHit 规则：命中控件(含 dropdown)优先；栏内空白= .none
if hit != .none {
    hudPressedBeginHit = hit
    hudPressedHit = hit
} else if insideBar {
    hudPressedBeginHit = .none
    hudPressedHit = nil
} else {
    hudPressedBeginHit = nil
    hudPressedHit = nil
}
```

macOS 同步（`mouseDown(with:)`）：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawViewMac.mouseDown(with:)
// After: 与 iOS 相同的 beginHit 规则
if hit != .none {
    hudPressedBeginHit = hit
    hudPressedHit = hit
} else if insideBar {
    hudPressedBeginHit = .none
    hudPressedHit = nil
} else {
    hudPressedBeginHit = nil
    hudPressedHit = nil
}
```

## 修改前后对比（行为）
- 修改前：
  - 点击 dropdown 选项（在 `barRect` 外）时，`beginHit` 被置 `nil`
  - `touchesEnded` 不触发 `.selectThread/.selectType`
  - 表现为“点了没反应”

- 修改后：
  - 点击 dropdown 选项时 `beginHit` 记录为对应的 `Hit`（例如 `.threadSelect(uuid)` / `.typeSelect(type)`）
  - 抬手触发正常执行 `.selectThread/.selectType`，并回写 `selectedThreadUUID/selectedRecordType`
  - 表现为“选项可切换且筛选立即生效”


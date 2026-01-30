# 20260130_172128_EventListHudBar_AddRefreshButton_MoveFromRecordList

## 目标

把“刷新”按钮从 `RecordList` 的 SwiftUI 顶部栏迁移到 `EventList` 的自绘顶部栏目（`EventListHudBar`）里，和 Thread/Type/缩放%/复位同一行，且支持：

- 刷新中（`isLoading == true`）时按钮显示“加载中…”并禁用
- 点击后触发原有 `RecordList.loadRecords()` 刷新逻辑（不改变业务实现，只改变入口位置）

## 修改前：刷新在 RecordList（SwiftUI）

刷新按钮位于 `RecordList` 顶部 `HStack`，直接调用 `loadRecords()`。

```swift
// File: Thread_Ver_0/RecordList.swift
// Before: SwiftUI 顶部刷新按钮
Button(action: loadRecords) {
    Label(isLoading ? "加载中..." : "刷新", systemImage: "arrow.clockwise")
        .font(.subheadline)
}
.buttonStyle(.plain)
.disabled(isLoading)
```

## 修改后：刷新在 EventListHudBar（自绘）

### 1) HUD 增加 Refresh Action / Layout / isLoading

在 `EventListHudBar` 中新增：

- `Action.refresh`
- `Layout.refreshRect`
- `Input.isLoading: Bool`（控制文字与禁用态）

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// After: 新增 refresh action + isLoading
enum Action: Equatable {
    case none
    case refresh
    case reset
    // ...
}
```

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// After: 命中 refreshRect（加载中时禁用）
func hitTest(point: CGPoint, input: Input) -> Action {
    if layout.refreshRect.contains(point) {
        return input.isLoading ? .none : .refresh
    }
    if layout.resetRect.contains(point) { return .reset }
    // ...
    return .none
}
```

### 2) EventList 增加刷新回调参数，并透传到原生绘制视图

`EventList` 新增参数：

- `isLoading: Bool`
- `onRefreshRequested: (() -> Void)?`

并透传到 iOS/macOS 的 `EventListDrawView`/`EventListDrawViewMac`，用于 HUD 绘制与点击触发。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// After: EventList 新增刷新参数
init(
  // ...
  selectedRecordType: Binding<Record.RecordType?> = .constant(nil),
  isLoading: Bool = false,
  onRefreshRequested: (() -> Void)? = nil
) { /* ... */ }
```

### 3) 原生视图处理 HUD 的 refresh 动作

iOS/macOS 在 HUD 命中 switch 中新增 `.refresh`：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: EventListDrawView.touchesBegan(_:with:)
// After: 点击 refresh 触发外部回调
case .refresh:
    hudBar.state.dropdown = .none
    if !isLoading {
        onRefreshRequested?()
    }
    setNeedsDisplay()
```

### 4) RecordList 移除旧刷新按钮，并把 loadRecords 作为回调注入 EventList

```swift
// File: Thread_Ver_0/RecordList.swift
// After: 刷新入口迁移到 EventList 顶部栏目
EventList(
  records: filteredRecords,
  threads: threads,
  height: availableHeight,
  scrollMultiplier: 1.0,
  camera: eventListCameraBinding,
  selectedThreadUUID: $selectedThreadUUID,
  selectedRecordType: $selectedRecordType,
  isLoading: isLoading,
  onRefreshRequested: { loadRecords() }
)
```

## 结果

- 顶部自绘栏目同一行新增“刷新/加载中…”按钮，与复位、缩放%、筛选控件共存。
- `RecordList` 不再单独绘制 SwiftUI 的刷新按钮，避免重复入口。
- 刷新仍复用原有 `loadRecords()` 逻辑，行为一致，仅入口迁移。


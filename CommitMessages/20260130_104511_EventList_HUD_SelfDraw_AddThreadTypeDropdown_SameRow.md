20260130_104511

## 目标

把页面顶部的 **Thread 下拉框** 与 **Type 下拉框**从 `RecordList` 的 SwiftUI `Picker` 改为 **EventList 原生自绘**，并与已实现的自绘 HUD（**缩放% + 复位**）放在**同一行**。

同时保持筛选状态的**单一真源**仍在 `RecordList`：HUD 内选择变化要回写到 SwiftUI 的 `@State selectedThreadUUID/selectedRecordType`，驱动 `filteredRecords` 更新。

## 修改前（Before）

### 1) `RecordList` 顶部存在两个 SwiftUI Picker

```swift
// File: Thread_Ver_0/RecordList.swift
// Before: SwiftUI Picker 作为 Thread/Type 下拉筛选
Picker("Thread", selection: $selectedThreadUUID) {
    Text("全部").tag(String?.none)
    ForEach(threads) { thread in
        Text(thread.title).tag(String?.some(thread.uuid))
    }
}
.pickerStyle(.menu)

Picker("类型", selection: $selectedRecordType) {
    Text("全部").tag(Record.RecordType?.none)
    Text("cue").tag(Record.RecordType?.some(.cue))
    Text("move").tag(Record.RecordType?.some(.move))
}
.pickerStyle(.menu)
```

### 2) EventList 的 HUD 只包含“缩放% + 复位”

Thread/Type 不在自绘 HUD 内，不能与缩放%/复位同一行统一成“画布 UI”。

## 修改后（After）

### 1) 移除 `RecordList` 顶部 SwiftUI Picker；筛选 UI 迁移到 EventList HUD

```swift
// File: Thread_Ver_0/RecordList.swift
// After: Thread/Type 筛选迁移到 EventList 自绘 HUD
// 顶部 HStack 不再绘制 Picker
```

并且把 `selectedThreadUUID/selectedRecordType` 通过 Binding 传入 `EventList`（仍由 RecordList 持有单一真源）：

```swift
// File: Thread_Ver_0/RecordList.swift
// After: 把筛选 Binding 传入 EventList
EventList(
    records: filteredRecords,
    threads: threads,
    height: availableHeight,
    scrollMultiplier: 1.0,
    camera: eventListCameraBinding,
    selectedThreadUUID: $selectedThreadUUID,
    selectedRecordType: $selectedRecordType
)
```

### 2) `EventList` API 扩展：新增筛选 Binding 参数（默认值为 nil）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// After: EventList 新增筛选 Binding（保持外部单一真源）
struct EventList: View {
    @Binding var selectedThreadUUID: String?
    @Binding var selectedRecordType: Record.RecordType?
}
```

### 3) iOS：HUD 同一行绘制 Thread / Type / 缩放% / 复位，并自绘下拉列表 + 命中逻辑

关键点：

- HUD 绘制仍在**屏幕坐标**（不随缩放/滚动）
- Thread/Type 控件与缩放%/复位同一行绘制
- 点击 Thread/Type 打开下拉；再次点击关闭
- 线程列表支持分页（↑上一页/↓下一页）避免 thread 多时下拉过长
- 选择后通过 `onFilterChanged` 回写到 SwiftUI

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// iOS: class EventListDrawView
// After: HUD 增加 Thread/Type 自绘下拉（同一行），并通过 onFilterChanged 回写
var selectedThreadUUID: String?
var selectedRecordType: Record.RecordType?
var onFilterChanged: ((String?, Record.RecordType?) -> Void)?

fileprivate var isHudDropdownOpen: Bool { hudDropdown != .none }

private func drawHUDScreenSpace(context: CGContext) {
    // 绘制：Thread control + Type control + percent + reset（同一行）
    // 若展开：绘制 dropdown list（含分页/选择项）
    // 并缓存 lastHudLayout.threadRect/typeRect/dropdownRect 用于命中
}

override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    // HUD 命中优先：
    // - resetRect: 复位
    // - threadRect/typeRect: 展开/收起
    // - dropdownRect: 分页/选择 -> 更新 selectedThreadUUID/selectedRecordType，并 onFilterChanged(...)
}
```

### 4) macOS：HUD 同一行绘制 Thread/Type 下拉，并在 mouseDown 做命中分流

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// macOS: class EventListDrawViewMac
// After: HUD 增加 Thread/Type 自绘下拉，并通过 onFilterChanged 回写
var selectedThreadUUID: String?
var selectedRecordType: Record.RecordType?
var onFilterChanged: ((String?, Record.RecordType?) -> Void)?

fileprivate var isHudDropdownOpen: Bool { hudDropdown != .none }

private func drawHUDScreenSpace(context: CGContext) {
    // 绘制：Thread / Type / percent / reset（同一行）
    // 绘制 dropdown list（含分页）
}

override func mouseDown(with event: NSEvent) {
    // HUD 命中优先：reset/thread/type/dropdown
    // 点击非 HUD 区域且 dropdown 打开时：先关闭并吞掉（避免误触内容）
}
```

### 5) 原生视图与 SwiftUI 的双向同步（避免 UI 交互时被 SwiftUI 回放打断）

在 `UIViewRepresentable` / `NSViewRepresentable` 中：

- 原生 -> SwiftUI：通过 `onFilterChanged` 回写 `selectedThreadUUID/selectedRecordType`
- SwiftUI -> 原生：当 dropdown 未打开时，才把 SwiftUI 的选择同步给原生（避免展开期间被外部状态刷新打断）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// After: EventListViewiOS.updateUIView / EventListViewMacOS.updateNSView
// 约束：dropdown 打开时不下发（避免抢写）
if !uiView.isHudDropdownOpen && (uiView.selectedThreadUUID != selectedThreadUUID || uiView.selectedRecordType != selectedRecordType) {
    uiView.selectedThreadUUID = selectedThreadUUID
    uiView.selectedRecordType = selectedRecordType
}
```

## 行为变化总结

- **Before**：Thread/Type 由 SwiftUI Picker 渲染；HUD（缩放%/复位）由 EventList 原生自绘渲染；不在同一行统一风格与命中体系。
- **After**：Thread/Type/缩放%/复位全部在 EventList HUD **同一行自绘**；筛选状态仍由 RecordList 单一真源持有，通过 Binding + onFilterChanged 双向同步。


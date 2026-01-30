20260130_112336

## 目标

把当前 `EventList` 顶部一行自绘 UI（`Thread 下拉` + `Type 下拉` + `缩放%` + `复位`）**封装成一个“栏目组件”**，避免逻辑散落在 iOS/macOS 两套 View 里，并统一：

- **布局/绘制**：同一行控件 + dropdown 列表绘制
- **命中/状态机**：命中优先级、dropdown 打开/关闭、分页、选择
- **外部回写**：宿主视图执行 Action（复位/选择）并走既有 camera/筛选回写链路

## 修改前（Before）

问题（根因）：

- HUD 的 **State/Layout/Draw/HitTest** 逻辑分别散落在：
  - `EventListDrawView`（iOS）
  - `EventListDrawViewMac`（macOS）
- 两端实现存在重复与分叉，后续每次改 UI/命中规则都需要同步改两份，容易不一致。

## 修改后（After）

### 1) 新增栏目组件：`EventListHudBar`

- **文件**：`Thread_Ver_0/EventMap/EventListHudBar.swift`
- **结构**：
  - `State`：dropdown 当前状态 + thread 分页起点
  - `Layout`：thread/type/%/reset/dropdown 的屏幕坐标 rect
  - `Input`：bounds、safeInsets、topFrozenBottomY、zoomScale、threads、当前选中值
  - `draw(context:input:)`：只负责**计算布局并绘制**，更新 `layout`
  - `hitTest(point:input:) -> Action`：只负责**命中→动作**（不直接改外部状态）

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// Type: EventListHudBar
// Feature: TopBar “栏目”自绘封装（draw + hitTest + 状态机）
struct EventListHudBar {
    enum Dropdown { case none, thread, type }
    enum Action {
        case none, reset
        case toggleThreadDropdown, toggleTypeDropdown, closeDropdown
        case threadPageUp, threadPageDown
        case selectThread(String?)              // nil=全部
        case selectType(Record.RecordType?)     // nil=全部
    }

    struct State { var dropdown: Dropdown = .none; var threadPageStart: Int = 0 }
    struct Layout { var threadRect, typeRect, percentRect, resetRect, dropdownRect: CGRect }
    struct Input {
        var bounds: CGRect
        var safeInsets: SafeInsets
        var topFrozenBottomY: CGFloat
        var zoomScale: CGFloat
        var threads: [Thread]
        var selectedThreadUUID: String?
        var selectedRecordType: Record.RecordType?
    }

    mutating func draw(context: CGContext, input: Input) { /* 统一绘制 */ }
    func hitTest(point: CGPoint, input: Input) -> Action { /* 统一命中 */ }
}
```

### 2) iOS/macOS 宿主视图只保留“输入→Action执行”

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`

#### iOS：`EventListDrawView`

把旧的 HUD 字段（`HudLayout/hudDropdown/threadDropdownStart/drawHUDScreenSpace`）替换为：

- `private var hudBar: EventListHudBar`
- `fileprivate var isHudDropdownOpen: Bool { hudBar.isDropdownOpen }`

绘制阶段只传入 input 并调用 `hudBar.draw(...)`：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// iOS: class EventListDrawView
// Function: drawHUDScreenSpace(context:)
private func drawHUDScreenSpace(context: CGContext) {
    let input = EventListHudBar.Input(
        bounds: bounds,
        safeInsets: .init(top: safeAreaInsets.top, left: safeAreaInsets.left, right: safeAreaInsets.right),
        topFrozenBottomY: topFrozenScreenBottomY(),   // 方案A：避开 pinned 冻结区
        zoomScale: zoomScale,
        threads: threads,
        selectedThreadUUID: selectedThreadUUID,
        selectedRecordType: selectedRecordType
    )
    hudBar.draw(context: context, input: input)
}
```

命中阶段在 `touchesBegan` 最前置调用 `hitTest`，宿主执行 Action 并回写：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// iOS: class EventListDrawView
// Function: touchesBegan(_:with:)
let action = hudBar.hitTest(point: p, input: hudInput)
switch action {
case .reset:
    setCameraFromExternal(.default, animated: false)
case .selectThread(let uuid):
    selectedThreadUUID = uuid
    onFilterChanged?(selectedThreadUUID, selectedRecordType)
case .selectType(let t):
    selectedRecordType = t
    onFilterChanged?(selectedThreadUUID, selectedRecordType)
case .toggleThreadDropdown, .toggleTypeDropdown, .threadPageUp, .threadPageDown, .closeDropdown:
    // 只修改 hudBar.state（dropdown / page）
    break
case .none:
    break
}
```

#### macOS：`EventListDrawViewMac`

同样替换为 `hudBar`，并在 `mouseDown` 前置 `hitTest`，宿主执行 Action：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// macOS: class EventListDrawViewMac
// Function: mouseDown(with:)
let action = hudBar.hitTest(point: clickLocation, input: hudInput)
// 命中则执行 Action 并 return；未命中才继续走圆点/内容命中
```

## 行为变化总结

- **Before**：HUD 逻辑在 iOS/macOS 两套 View 内重复实现，维护成本高，容易不一致。
- **After**：HUD 作为“栏目组件”被封装为 `EventListHudBar`，iOS/macOS 复用统一的 draw/hitTest/state；宿主视图只负责执行 Action 与回写链路。


---
name: EventList 顶部栏目封装(方案A)
overview: 将当前自绘 HUD 行（Thread/Type 下拉 + 缩放% + 复位）重构为可复用的“栏目”组件：抽离布局/绘制/命中与状态机到 HudBar，iOS/macOS 视图仅负责提供输入与执行 Action，从根因上消除散落与重复逻辑。
todos:
  - id: add-hudbar-component
    content: 新增 EventListHudBar（State/Layout/Input/Action + draw + hitTest），抽离现有 HUD 行逻辑
    status: pending
  - id: refactor-ios-to-hudbar
    content: iOS EventListDrawView 改为使用 hudBar/hudState，移除散落 HUD 字段与 drawHUDScreenSpace 逻辑
    status: pending
  - id: refactor-macos-to-hudbar
    content: macOS EventListDrawViewMac 改为使用 hudBar/hudState，统一命中/关闭 dropdown 行为
    status: pending
  - id: unify-outside-tap-close
    content: 统一 iOS/macOS：dropdown 打开时点击非 HUD/非 dropdown 先关闭并吞掉，避免误触列表
    status: pending
  - id: keep-bindings-stable
    content: 保留 representable 的 isHudDropdownOpen gating 与 onFilterChanged/onCameraChanged 回写链路，避免交互期间抢写
    status: pending
---

# EventList 顶部栏目封装（方案A：HudBar）

## 目标

- 把当前自绘 HUD 一行（`Thread 下拉`、`Type 下拉`、`缩放%`、`复位`）封装成一个“栏目组件”。
- **同一套状态机/命中规则**在 iOS/macOS 复用，主绘制视图只做“输入→Action 执行”。
- 继续满足：
- **屏幕坐标 HUD**（不随 `zoomScale/contentOffset` 缩放或滚动）
- **方案A pinned 避让**（iOS 使用 `topFrozenScreenBottomY()` 计算 `topAvoidY`）
- **单一真源**：筛选状态仍在 `RecordList`；复位仍走 `EventListCamera` → representable → `@AppStorage` 链路

## 现状（需要被封装的散落点）

- iOS HUD 状态/绘制/命中：[`Thread_Ver_0/EventMap/EventList.swift`](/Users/shaun/Library/Mobile%20Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift) `EventListDrawView`
- HUD 状态：`HudLayout`、`hudDropdown`、`threadDropdownStart`、`selectedThreadUUID`、`selectedRecordType`、`onFilterChanged`
- 避让计算：`topFrozenScreenBottomY()`
- 绘制：`drawHUDScreenSpace(context:)`
- 命中：`touchesBegan` 最前置分流
- macOS HUD 状态/绘制/命中：同文件 `EventListDrawViewMac`
- `drawHUDScreenSpace(context:)` + `mouseDown` 分流

## 封装形态（方案A）

新增一个 HudBar 组件（建议放在同文件底部或新文件）：

- **State**：dropdown 当前展开项、thread 分页起点（以及未来可扩展的 pressed/hover）
- **Layout**：缓存同一行控件 rect（thread/type/%/reset/dropdown）
- **Input**：bounds、safeInsets、topAvoidY、zoomScale、threads、当前选中值
- **draw(context,input, state) -> layout**：只负责“画 + 计算 rect”
- **hitTest(point,input, state, layout) -> Action**：只负责“命中→动作”，不直接改外部状态
- **Action**：reset、toggle dropdown、page up/down、select thread/type、close dropdown、none

## 文件与改动点

- （建议新增）[`Thread_Ver_0/EventMap/EventListHudBar.swift`](/Users/shaun/Library/Mobile%20Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventListHudBar.swift)
- 实现 `EventListHudBar`（可用 `#if os(iOS)`/`#if os(macOS)` 做颜色/字体适配；布局/状态机逻辑保持一致）
- 更新 [`Thread_Ver_0/EventMap/EventList.swift`](/Users/shaun/Library/Mobile%20Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift)
- iOS `EventListDrawView`：
  - 删除/收敛现有 HUD 字段与 `drawHUDScreenSpace` 逻辑，改为持有 `hudBar` + `hudState`。
  - `draw(_:)`：在 world transform `restoreGState()` 后调用 `hudBar.draw(...)`。
  - `touchesBegan`：最前置 `hudBar.hitTest(...)`，按 Action 执行：
  - `reset` → `setCameraFromExternal(.default, animated:false)`
  - `selectThread/selectType` → 更新本地 `selected*` + `onFilterChanged?(...)`
  - `toggle/page/close` → 更新 `hudState`
  - `dropdown 打开时点击非 HUD/非 dropdown` → `close` 并吞掉（与 macOS 行为统一，避免误触列表/圆点）
  - `fileprivate var isHudDropdownOpen` 仍保留（但改为从 `hudState.dropdown != .none` 派生），以便 representable update 时避免抢写。
  - `topFrozenScreenBottomY()` 保留在 iOS 视图里（因为它依赖 pinned/anchored 状态），输出成 `topAvoidY` 喂给 hudBar。
- macOS `EventListDrawViewMac`：
  - 同样改为 `hudBar + hudState`，`draw(_:)` screen-space 阶段调用 `hudBar.draw(...)`。
  - `mouseDown` 前置 `hudBar.hitTest(...)`，并保持“dropdown 打开时点击非 HUD 先关闭并吞掉”。

## 回写链路不变（关键约束）

- 复位依然只改 `EventListDrawView(.setCameraFromExternal)`，触发 `onCameraChanged` 回写到 SwiftUI binding，再由 `RecordList` 写入 `@AppStorage`。
- Thread/Type 的选择：只通过已有 `onFilterChanged` 回写 binding，`RecordList.filteredRecords` 自动刷新。

## 验收要点

- Thread/Type/%/复位在同一行显示；Thread 多时分页可用。
- dropdown 打开时：
- 点击外部区域会先关闭 dropdown 且不触发列表内容（iOS/macOS 一致）。
- iOS 顶部 pinned 堆叠存在时：HUD `topAvoidY` 正确下移不遮挡。
- 复位与筛选回写不产生抖动/抢写（代表 `isHudDropdownOpen` gating 正常工作）。
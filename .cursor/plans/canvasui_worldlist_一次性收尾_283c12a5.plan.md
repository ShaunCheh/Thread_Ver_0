---
name: CanvasUI_WorldList_一次性收尾
overview: 把 EventList 的 world 列表在方案A下“一次性做完”：iOS/macOS 双端能力对齐（pinned/anchored/连线/overlay/命中与交互），并将 world 列表升级为独立可复用组件，让 EventList.swift 退化为平台壳+绑定/相机管理。
todos:
  - id: world-state-shared
    content: 新增共享 world state/index map（UUID 驱动）并替换 iOS/macOS 各自字段
    status: pending
  - id: world-module-actions
    content: 定义 WorldAction/WorldRuntime/WorldHitTest，形成可 handle 的 world 模块入口
    status: pending
  - id: macos-parity
    content: macOS 接入完整 pinned/anchored/连线/overlay，并统一走 world 模块
    status: pending
  - id: eventlist-shell-refactor
    content: EventList.swift 收敛为平台壳：HUD 分流 + world 分流 + transform/viewport 管理
    status: pending
  - id: manual-acceptance
    content: 按验收步骤回归 iOS/macOS 行为一致性与稳定性
    status: pending
---

# CanvasUI 方案A：WorldList 一次性收尾计划

## 目标与完成标准

- **双端一致**：macOS 与 iOS 在 world 列表层面能力一致：
  - pinnedTop / pinnedBottom / anchored 悬浮绘制与逻辑一致
  - 绿圈拖拽的虚线连线一致
  - 红/蓝/黄 overlay 高亮一致
  - 命中与交互语义一致（按下高亮、抬手触发、滑出取消；拖拽过程保持 capture）
- **结构收敛**：world 列表成为独立模块（类似 controller/element），集中负责：
  - world 绘制（虚拟化、悬浮层、overlay、连线）
  - world hitTest（item rect/circle rect/lane rect）
  - world 交互决策（linking/selection/pin/anchor 的状态机与动作产出）
  - EventList.swift 仅负责：平台事件入口（touch/mouse/scrollWheel/magnify）、相机（scale/offset）与 SwiftUI 绑定、以及把动作（Action）转成外部回调（编辑/预览/刷新等）

## 现状基线（关键文件）

- HUD 已完成 CanvasUI 迁移：
  - [Thread_Ver_0/EventMap/EventList.swift](Thread_Ver_0/EventMap/EventList.swift)
  - [Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift](Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift)
- world 渲染已部分抽离：
  - [Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift](Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift)
  - iOS/macOS 的“日期Header+Record行”虚拟化已统一走 `drawVisibleItems(...)`
  - iOS 的 pinned/overlay/连线的绘制模板已进一步抽离
- transform 已统一：
  - [Thread_Ver_0/EventMap/CanvasUI/CanvasWorld.swift](Thread_Ver_0/EventMap/CanvasUI/CanvasWorld.swift)
  - [Thread_Ver_0/EventMap/CanvasUI/CanvasWorldRenderer.swift](Thread_Ver_0/EventMap/CanvasUI/CanvasWorldRenderer.swift)

## 总体架构落点

- 新增一个**WorldList 模块**（推荐 controller+纯函数拆分）：
  - `EventListWorldRuntime`：跨平台 retained state（UUID 驱动），包含 linking/selection/pinned/anchored/circleLineStates 等
  - `EventListWorldHitTest`：基于 transform + rect provider 的命中计算
  - `EventListWorldRenderer`：调用现有 `EventListCanvasWorldList`（继续扩展）完成绘制
  - `EventListWorldAction`：对外输出动作（select/pin/unpin/startLink/commitLink/openAttachment/edit 等）

## 数据与事件流（关键）

```mermaid
sequenceDiagram
    participant Host as "EventList(host)"
    participant Hud as "EventListCanvasHud"
    participant World as "EventListWorldList"

    Host->>Hud: "pointer(screen)"
    alt "命中HUD"
        Hud-->>Host: "HudAction"
        Host-->>Host: "更新绑定/触发刷新/重绘"
    else "命中列表视口"
        Host->>World: "pointer(screen)+transform"
        World-->>Host: "WorldAction(s)"
        Host-->>Host: "更新 worldState/camera/回调(编辑/预览)"
    end
    Host->>Host: "setNeedsDisplay"
```

> 说明：World 模块内部用 `CanvasWorldTransform.screenToWorld(...)` 把 screen pointer 转为 world 点；并通过 capture 规则保证拖拽/连线过程不被 HUD 或滚动抢占。

## 具体实施步骤

### A. 抽出跨平台 world 状态（根因级收敛）

- 新增共享文件（放在 `Thread_Ver_0/EventMap/` 或 `Thread_Ver_0/EventMap/CanvasUI/World/`）：
  - `EventListWorldState.swift`：
    - `anchoredRecordUUID` / `anchoredEdge`
    - `pinnedTopRecordUUIDs` / `pinnedBottomRecordUUIDs`
    - `selectedRecordUUIDs`
    - `linkingState` / `anchorStack`
    - `circleLineStates`（UUID + touchPoint + 去重字段）
  - `EventListWorldIndexMap.swift`：
    - `recordIndexByUUID` 的构建与去重策略（沿用你当前“保留第一个并打 error log”的根因修复思路）
  - 目标：iOS/macOS **不再各自持有一套状态字段**，避免未来能力不一致与 bug 分叉。

### B. 让 world 列表变成“可 handle 的模块”（渲染+命中+交互决策集中）

- 在 `EventListCanvasWorldList.swift` 基础上继续扩展（或拆分成多个文件，避免单文件膨胀）：
  - `EventListCanvasWorldList.drawVisibleItems(...)`：保留
  - `drawPinnedOverlays(...)`：保留
  - 新增/迁移：
    - 圆圈 hitTest：给定 record rect，返回绿/红/橙/蓝圆圈的 screen/world rect（按现有几何）
    - 记录行 hitTest：给定 worldPoint → recordIndex（沿用现有 `indexAt(worldPoint:)` 逻辑，但入口集中）
    - linking 会话：开始/更新/结束（输出 Action：需要 pin/unpin/创建连接/触发触感等）

### C. macOS 能力补齐（对齐 iOS）

- 在 macOS `EventListDrawViewMac` 中：
  - 接入与 iOS 相同的 world state（不再只靠局部逻辑/缺省 false）
  - 统一调用：
    - `drawPinnedOverlays(...)`
    - overlay/连线的 helper（你已在 iOS 使用）
  - 输入层：
    - mouseDown/mouseDragged/mouseUp → 作为单指 pointer 进入 world handle
    - scrollWheel：优先 HUD 横向滚动，其次列表纵向滚动（保持你现有优先级），并确保 dragging session 不被 scrollWheel 打断
    - magnify：缩放时禁止进入 linking/circle drag（与 iOS `gestureRecognizerShouldBegin` 语义一致）

### D. EventList.swift 退化为平台壳（最终形态）

- iOS/macOS 的 `draw`：
  - 先画 HUD（screen space）
  - 再 `canvasWithWorldContext`：只负责提供 transform + viewport clip，然后调用 world renderer
- iOS touches / macOS mouse：
  - 统一分流：
    - 命中 HUD → `dispatchCanvasHudPointer(...)`
    - 否则 → `dispatchWorldPointer(...)`（新增）
  - `dispatchWorldPointer(...)` 负责：构造 transform，调用 world 模块 handle，消费 Action 并触发重绘/回调

### E. 回归与验收（手工步骤，保证“一次性做完”不回退）

- iOS：
  - 缩放/滚动/横向画板 → 列表仍正确虚拟化
  - 绿圈拖拽：虚线连线、目标行红色 overlay、释放触发行为
  - 红圈多选：蓝色 overlay
  - linking source：黄色 overlay
  - pinnedTop/pinnedBottom/anchored：随滚动正确悬浮且不重复绘制
  - 切换 thread/type 过滤：UUID 状态仍不越界、不残留
- macOS：逐项对齐 iOS 同样的行为与视觉（按你选择的“完全对齐”标准）

## 风险与控制

- **风险：双端输入模型差异**（iOS 多点触控 vs macOS 鼠标）
  - 控制：将 world 交互统一抽象为 pointer + capture；macOS 以单 pointer 模拟拖拽会话
- **风险：重构过大导致回归**
  - 控制：按“先抽 state 与 action、再迁 draw、再迁 hitTest/handle”的顺序逐步替换，每步都保持可运行
---
name: EventList HUD自绘方案A
overview: 把缩放百分比与复位按钮从 SwiftUI overlay 改为原生自绘 HUD，并按方案A在顶部冻结(pinned)区域下方自动避让；同时保证点击复位走现有 camera 单一真源与持久化链路。
todos:
  - id: remove-swiftui-hud
    content: 移除/隐藏 RecordList.swift 右上角 SwiftUI HUD（避免与自绘重复）
    status: pending
  - id: ios-draw-hud
    content: 在 EventListDrawView(iOS) 添加 drawHUDScreenSpace + lastHudLayout，并在 draw(_:) 的屏幕坐标阶段绘制 HUD
    status: pending
  - id: ios-hit-test-hud
    content: 在 touchesBegan 最前置 HUD resetRect 命中，命中则 setCameraFromExternal(.default) 并吞掉事件
    status: pending
  - id: macos-draw-hud
    content: 在 EventListDrawViewMac(macOS) 添加 drawHUDScreenSpace + lastHudLayout，并在 draw(_:) 屏幕坐标阶段绘制 HUD
    status: pending
  - id: macos-hit-test-hud
    content: 在 mouseDown 最前置 HUD resetRect 命中，命中则 setCameraFromExternal(.default) 并 return
    status: pending
  - id: verify-pinned-avoid
    content: 实现 iOS topFrozenScreenBottomY()：基于 pinnedTopIndices/anchoredEdge 计算避让高度，并验证 HUD 不遮挡冻结卡片
    status: pending
---

# EventList HUD自绘（方案A：避开顶部冻结区）

## 目标

- 将 `RecordList` 右上角的“缩放百分比 HUD + 复位按钮”改为 **EventList 原生自绘**（iOS/macOS 都支持）。
- **HUD 使用屏幕坐标**（不随 `zoomScale` 缩放、不随 `contentOffset` 滚动）。
- **方案A**：HUD 自动避开“顶部冻结/堆叠 pinned 的卡片区域”，避免遮挡与交互冲突。
- 复位要通过现有 `EventListCamera` 单一真源链路回写到 `@AppStorage`（不引入新的状态源）。

## 现状定位（关键代码）

- SwiftUI HUD/复位当前在 [`Thread_Ver_0/RecordList.swift`](/Users/shaun/Library/Mobile%20Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/RecordList.swift) 的 `ZStack(alignment: .topTrailing)` 里：
- `Text("\(Int((storedCameraScale * 100).rounded()))%")`
- `Button("复位") { storedCameraScale=1; storedCameraOffsetX=0; storedCameraOffsetY=0 }`
- 原生视图已经具备外部复位入口且会回写 binding：
- iOS `EventListDrawView.setCameraFromExternal(_:animated:)` 会 `onCameraChanged?(camera)`（非 animated 分支明确回写）。
- macOS `EventListDrawViewMac.setCameraFromExternal(_:animated:)` 同理。

## 方案A核心：HUD 位置 = max(安全区顶部, 顶部冻结区底部) + margin

### 顶部冻结区高度（iOS）

- `pinnedTopIndices.count` + “单锚贴顶 anchored（若不在 pinnedTop/pinnedBottom 中）” 计算冻结行数。
- 冻结区在屏幕坐标的底部：
- `bottomWorld = edgePadding + (count-1)*(itemHeight+spacing) + itemHeight`
- `bottomScreen = bottomWorld * zoomScale`

## 具体改造点

### 1) 移除 SwiftUI overlay HUD（避免重复）

- 文件：[`Thread_Ver_0/RecordList.swift`](/Users/shaun/Library/Mobile%20Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/RecordList.swift)
- 将 `ZStack(alignment: .topTrailing)` 内的 HUD `HStack` 删除（或用一个 feature flag 暂时隐藏），只保留 `EventList(...)` 本体。

### 2) iOS：在 `EventListDrawView` 内实现自绘 HUD + hit-test

- 文件：[`Thread_Ver_0/EventMap/EventList.swift`](/Users/shaun/Library/Mobile%20Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift)
- 位置：`class EventListDrawView`（iOS）

实现要点：

- 新增 HUD 布局缓存：`lastHudLayout`（包含 percent 文本 rect、reset 按钮 rect，均为**屏幕坐标**）。
- 在 `draw(_:)`：
- world transform 块：`scaleBy(zoomScale)` + `translateBy(-contentOffsetX, -contentOffset)` 绘制世界内容。
- `context.restoreGState()` 回到屏幕坐标后，调用 `drawHUDScreenSpace(context: drawingBounds:)`。
- `drawHUDScreenSpace` 负责：
- 计算 `topAvoidY = max(safeAreaInsets.top + 8, topFrozenScreenBottomY() + 8)`
- 右上角绘制：`"{scalePercent}%"`（monospacedDigit 风格近似）+ 圆角矩形“复位”按钮。
- 写回 `lastHudLayout.resetRect`。
- 点击分流：在 `touchesBegan` 的最前面先做 HUD hit-test：
- 若触点在 `resetRect` 内：调用 `setCameraFromExternal(.default, animated: false)` 并 `return`（吞掉事件，避免触发圆圈/滚动）。

### 3) macOS：在 `EventListDrawViewMac` 内实现自绘 HUD + hit-test

- 文件：同上 `EventList.swift`
- 位置：`class EventListDrawViewMac`（macOS）

实现要点：

- 类似 iOS：在 `draw(_:)` world transform `restoreGState()` 后画 HUD。
- macOS 顶部冻结目前未实现 pinned（当前 draw 路径没有 pinned/anchored 参与），方案A先按 `topAvoidY = 8`（或等价的 safe margin）放置。
- 点击分流：在 `mouseDown(with:)` 里先判断 `resetRect.contains(clickLocation)`，命中则 `setCameraFromExternal(.default, animated: false)` 并 `return`。

### 4) 保证持久化链路不变

- 自绘 HUD 的复位只改 `EventList` 的 `camera`（通过 `setCameraFromExternal` → `onCameraChanged` → representable → `RecordList` 的 `eventListCameraBinding.set` → `@AppStorage`）。
- 不在原生 view 里直接访问 `@AppStorage`，避免引入第二个真源。

## 验收清单（手工）

- 缩放/平移后：右上角 HUD 显示正确百分比。
- 顶部有 pinned 堆叠时：HUD 自动下移到 pinned 底部下方，不遮挡 pinned 卡片。
- 点击“复位”：scale 回到 100%，offsetX/offsetY 回到 0，且下一次进入页面仍为复位状态（证明持久化仍生效）。
- HUD 区域点击不会误触发圆圈/滚动；非 HUD 区域交互保持原样。
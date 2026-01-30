20260130_125922

## 背景

你要求对顶部“栏目”（Thread/Type/%/复位）做两件事：

1. **方案实现**：栏目需要显式指定长宽（本次按方案1：`520×32`、居中、窄屏整体缩放 `scaleDown`）。
2. **问题修复**：点击 `Thread`/`Type` 没有出现下拉框。

## 修改前（Before）

### 1) 栏目尺寸不是显式固定值

栏目面板的 `barRect` 宽高主要来自：

- `barRect.width = rightX - leftX`（随屏幕宽度变化）
- `barRect.height = reset 按钮的文字测量 + padding`（不等于固定 32）

### 2) 点击 Thread/Type 不出现下拉（根因）

封装 HUD 后，dropdown 的状态存放在 `hudBar.state.dropdown` 中，但点击后**没有触发重绘**（之前旧实现里 `hudDropdown` 带 `didSet { setNeedsDisplay() }`）。

所以表现为：状态变了，但画面不刷新 → 下拉框看不到。

## 修改后（After）

### 1) 方案1落地：显式 520×32，居中，窄屏整体缩放

- **文件**：`Thread_Ver_0/EventMap/EventListHudBar.swift`
- **函数**：`EventListHudBar.draw(context:input:)`

实现要点：

- `Input` 增加显式配置：
  - `barSize`：`CGSize(width: 520, height: 32)`
  - `align`：`.center`
  - `overflow`：`.scaleDown`
- 绘制改为“局部坐标 + 统一变换”：
  - 先计算 `scaleFactor = min(1, availableW / 520)`（窄屏时 < 1）
  - `context.translateBy(originX, originY)` + `context.scaleBy(scaleFactor, scaleFactor)`
  - 在 base `520×32` 内绘制面板/控件/dropdown
  - 将 baseRect 映射为屏幕坐标 rect，缓存到 `layout.*Rect`，保证命中准确

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// Function: EventListHudBar.draw(context:input:)
// Feature: Explicit size bar (520×32), center aligned, scaleDown on narrow screens
let baseW = input.barSize.width
let baseH = input.barSize.height
let availableW = bounds.width - safeInsets.left - safeInsets.right - 24
let scaleFactor = min(1, availableW / baseW)

// 居中对齐
let originX = bounds.midX - (baseW * scaleFactor) / 2
let originY = topAvoidY

context.saveGState()
context.translateBy(x: originX, y: originY)
context.scaleBy(x: scaleFactor, y: scaleFactor)
// 在 base 520×32 坐标内绘制
// ...
context.restoreGState()
```

并修复 macOS 圆角矩形绘制的兼容性（不依赖 `NSBezierPath.cgPath`）：

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// Function: drawRoundedRect(context:rect:radius:fill:stroke:lineWidth:)
// Fix: use CGPath(roundedRect) for both iOS/macOS
let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
context.addPath(path)
```

### 2) 问题修复：点击 Thread/Type 能正常出现下拉框

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **函数**：
  - iOS：`EventListDrawView.touchesBegan(_:with:)`
  - macOS：`EventListDrawViewMac.mouseDown(with:)`

修复点：

- 当 HUD 命中并执行 `hudBar` 的 `Action`（toggle/page/select/close/reset）后，显式调用重绘：
  - iOS：`setNeedsDisplay()`
  - macOS：`needsDisplay = true`

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// iOS: Function EventListDrawView.touchesBegan(_:with:)
// Fix: after changing hudBar.state.dropdown, force redraw
case .toggleThreadDropdown:
    hudBar.state.dropdown = (hudBar.state.dropdown == .thread) ? .none : .thread
    setNeedsDisplay()
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// macOS: Function EventListDrawViewMac.mouseDown(with:)
// Fix: after changing hudBar.state.dropdown, force redraw
case .toggleTypeDropdown:
    hudBar.state.dropdown = (hudBar.state.dropdown == .type) ? .none : .type
    needsDisplay = true
```

## 行为变化总结

- **Before**：栏目尺寸非显式固定；窄屏无统一缩放策略；dropdown 状态变化不触发重绘导致无法展开。
- **After**：栏目显式 520×32、居中、窄屏整体缩放；点击 Thread/Type 可正常展开下拉框（状态变化后强制重绘）。 


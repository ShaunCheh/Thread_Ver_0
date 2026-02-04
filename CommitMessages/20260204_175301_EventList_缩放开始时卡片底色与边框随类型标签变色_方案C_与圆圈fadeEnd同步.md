# 20260204_175301_EventList_缩放开始时卡片底色与边框随类型标签变色_方案C_与圆圈fadeEnd同步

本文记录：当 `EventList` 缩放开始（`zoomScale < 1`）时，让每个 event 卡片（矩形）的**底色与边框**开始变化，并最终变为与其 `cue/move` **标签 pill 底色一致**；且该变化进度与右侧圆圈消失使用**同一个 fadeEnd 映射**（`decorVisibility`），到阈值后直接达到最终颜色并固定。

## 目标（如实）

- `zoomScale >= 1.0`：卡片保持原有灰底/灰边框
- `1.0 > zoomScale > fadeEnd`：卡片底色与边框逐步向标签底色过渡（cue=橙@0.9，move=绿@0.9）
- `zoomScale <= fadeEnd`：卡片底色与边框应**直接变为**标签底色（含 alpha=0.9），并固定不再变化

> 同步关系：使用同一条 `eventListDecorVisibility(zoomScale:fadeEnd:)` 计算的 `decorVisibility`，并令 `tintProgress = 1 - decorVisibility`。

---

## 修改前

### 1) 卡片绘制是“单函数全包”（背景/边框/文本/标签一次画完）

```swift
// Thread_Ver_0/EventMap/EventEntity.swift
// private static func drawIOS(record:in:context:dateHeader:)
// 修改前：背景与边框总是灰色；不随缩放变化
let backgroundPath = UIBezierPath(roundedRect: rect, cornerRadius: 8)
context.setFillColor(UIColor.systemGray6.cgColor)
backgroundPath.fill()

context.setStrokeColor(UIColor.systemGray4.cgColor)
context.setLineWidth(1)
backgroundPath.stroke()

// ... 绘制 detail 文本 ...
// ... 绘制 cue/move 标签 pill（橙/绿，alpha=0.9） ...
```

### 2) WorldList 绘制 record 行时只调用 `EventEntity.draw(...)`

```swift
// Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
// static func drawVisibleItems(...)
// 修改前：record 行绘制只画卡片（灰底）+ 右侧圆圈装饰
EventEntity.draw(record: record, in: itemRect, context: context)
drawRecordDecor(context: context, itemRect: itemRect, record: record, style: recordDecorStyle, decorVisibility: decorVisibility)
```

Pinned overlays（顶部堆叠/底部堆叠/单锚）同样只调用 `EventEntity.draw(...)`。

---

## 修改后（方案C：背景层/内容层拆分）

### 1) `EventEntity` 拆成“背景层 / 内容层”

- 新增 `EventEntity.drawBackground(record:in:context:tintProgress:)`：只画**背景+边框**
- 新增 `EventEntity.drawContent(record:in:context:dateHeader:)`：只画**文本+标签 pill**
- 旧的 `EventEntity.draw(...)` 仍保留并保持旧行为（`tintProgress=0`，即灰底不变），避免其他调用方受影响

```swift
// Thread_Ver_0/EventMap/EventEntity.swift
// static func drawBackground(record:in:context:tintProgress:)
// 修改后：tintProgress=0 -> 灰底；tintProgress=1 -> 与标签底色一致（含 alpha）
static func drawBackground(record: Record, in rect: CGRect, context: CGContext, tintProgress: CGFloat) {
    // iOS/macOS 分平台实现：drawBackgroundIOS / drawBackgroundMacOS
}
```

```swift
// Thread_Ver_0/EventMap/EventEntity.swift
// static func drawContent(record:in:context:dateHeader:)
// 修改后：只画文本与 cue/move 标签 pill；不再负责画背景/边框
static func drawContent(record: Record, in rect: CGRect, context: CGContext, dateHeader: String? = nil) {
    // iOS/macOS 分平台实现：drawContentIOS / drawContentMacOS
}
```

### 2) 背景/边框颜色插值（与标签色一致，含 alpha）

iOS 侧：为了深浅色一致性，先 `resolvedColor` 再提取 RGBA 做线性插值（包含 alpha），确保 `t=1` 完全等于标签底色：

```swift
// Thread_Ver_0/EventMap/EventEntity.swift
// private static func drawBackgroundIOS(record:in:context:tintProgress:)
let baseFill = UIColor.systemGray6
let baseStroke = UIColor.systemGray4
let target = (record.type == .cue)
    ? UIColor.systemOrange.withAlphaComponent(0.9)
    : UIColor.systemGreen.withAlphaComponent(0.9)

let t = clamp01(tintProgress)
let fill = lerpColor(baseFill, target, t: t)
let stroke = lerpColor(baseStroke, target, t: t)

context.setFillColor(fill.cgColor)
backgroundPath.fill()
context.setStrokeColor(stroke.cgColor)
backgroundPath.stroke()
```

macOS 侧：转换到 `.deviceRGB` 后做 RGBA 插值（含 alpha），同样保证 `t=1` 与标签底色一致：

```swift
// Thread_Ver_0/EventMap/EventEntity.swift
// private static func drawBackgroundMacOS(record:in:context:tintProgress:)
let baseFill = NSColor.systemGray.withAlphaComponent(0.1)
let baseStroke = NSColor.systemGray.withAlphaComponent(0.3)
let target = (record.type == .cue)
    ? NSColor.systemOrange.withAlphaComponent(0.9)
    : NSColor.systemGreen.withAlphaComponent(0.9)

let t = clamp01(tintProgress)
let fill = lerpColor(baseFill, target, t: t)
let stroke = lerpColor(baseStroke, target, t: t)
// ... fill + stroke ...
```

### 3) 上层（WorldList）用 `decorVisibility` 驱动卡片 tintProgress（与圆圈 fadeEnd 同步）

`EventList.swift` 已经计算并下发 `decorVisibility`（圆圈缩放/淡出用的同一个量）。本次在绘制 record 行时复用它：

```swift
// Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
// static func drawVisibleItems(...)
// 修改后：tintProgress = 1 - decorVisibility（与圆圈同一 fadeEnd 映射）
let tintProgress = max(0, min(1, 1 - decorVisibility))
EventEntity.drawBackground(record: record, in: itemRect, context: context, tintProgress: tintProgress)
EventEntity.drawContent(record: record, in: itemRect, context: context, dateHeader: nil)

// 右侧圆圈装饰仍按 decorVisibility 缩小/淡出
drawRecordDecor(context: context, itemRect: itemRect, record: record, style: recordDecorStyle, decorVisibility: decorVisibility)
```

Pinned overlays（顶部堆叠/底部堆叠/单锚）同样改为先背景后内容，并使用同一个 `tintProgress`，保证所有卡片在缩放时表现一致。

---

## 行为变化说明（与 fadeEnd 的关系）

- `decorVisibility` 是通过 `eventListDecorVisibility(zoomScale:fadeEnd:)` 得到的（圆圈淡出同用它）。\n
- 令 `tintProgress = 1 - decorVisibility` 后：\n
  - `zoomScale >= 1` → `decorVisibility=1` → `tintProgress=0` → 卡片保持灰底\n
  - `zoomScale <= fadeEnd` → `decorVisibility=0` → `tintProgress=1` → 卡片底色/边框直接达到标签色并固定\n


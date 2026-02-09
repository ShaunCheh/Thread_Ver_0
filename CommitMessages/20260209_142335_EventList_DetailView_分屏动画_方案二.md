20260209_142335_EventList_DetailView_分屏动画_方案二

## 目标

在 `EventMap` 中新增一个 `DetailView`（`CALayer` 自绘），并实现 **方案二** 的交互与布局：

- **点击 `EventList` 中某条记录的矩形卡片（非圆圈）**后，在列表下方出现 `DetailView`
- `DetailView` 出现时带动画：**分割线从底部上移到屏幕中线**（默认 50/50）
- 分割线支持 **拖拽**，动态调整上下两块区域高度

## 修改前 vs 修改后（行为）

- **修改前**：
  - `EventList` 独占整个区域（无上下分屏）。
  - 点击记录矩形（非圆圈区域）没有“展开详情”的语义：触摸/鼠标主要用于滚动/缩放/圆圈交互。

- **修改后**：
  - 点击任意记录矩形（非圆圈）：
    - 下方出现 `DetailView`
    - 分割线从底部动画上移至中线（50/50）
  - 分割线可拖拽，实时调整上下高度。
  - **未展开时隐藏分割线与拖拽手柄**，避免挡住列表底部交互。

## 关键实现点（机制/根因）

- **为什么做原生分屏容器**：
  - `EventList` 当前是原生 `UIView/NSView` 自绘（非纯 SwiftUI 列表）。
  - 方案二需要“分割线动画 + 拖拽实时重排 + 不影响现有手势体系”，用原生容器管理两个子 View（list + detail）最直接、控制力最强。

- **点击行矩形 vs 滚动 的根因处理**：
  - iOS 端原本“非圆圈区域”一律走 `ScrollResponder`，会吞掉“点击行”的语义。
  - 本次新增 `RowTapOrScrollResponder`：小位移视为 tap（触发 `onRecordRectTap`），超阈值垂直拖动则退化为滚动（复用原滚动惯性与日志语义），并保持 `touchesMoved` 中“同一时刻只允许一个 ScrollResponder 驱动滚动”的门控逻辑不变。
  - macOS 端改为 **mouseUp 判定 click（小位移）**，避免拖拽滚动时误触发行点击。

## 代码变更（按文件，摘录关键片段）

### 1) 新增 `Thread_Ver_0/EventMap/DetailView.swift`

- **新增**：`DetailDrawLayer: CALayer`，在 `draw(in:)` 中自绘背景与文字 “Detail”
- **新增**：iOS/macOS 两端的 `DetailView` Host（承载 layer，负责 frame/scale 同步与重绘）

```swift
// File: Thread_Ver_0/EventMap/DetailView.swift | Class: DetailDrawLayer | Func: draw(in:)
final class DetailDrawLayer: CALayer {
    override func draw(in ctx: CGContext) {
        let rect = bounds
        guard rect.width > 1, rect.height > 1 else { return }

        #if os(iOS)
        let bg = UIColor.secondarySystemBackground.cgColor
        let textColor = UIColor.label
        let font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        #elseif os(macOS)
        let bg = NSColor.windowBackgroundColor.withAlphaComponent(0.95).cgColor
        let textColor = NSColor.labelColor
        let font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        #endif

        ctx.saveGState()
        ctx.setFillColor(bg)
        ctx.fill(rect)

        // title text: "Detail"
        let title = "Detail" as NSString
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .left
        paragraphStyle.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        let textRect = rect.insetBy(dx: 16, dy: 12)
        title.draw(in: textRect, withAttributes: attrs)

        ctx.restoreGState()
    }
}
```

### 2) 新增 `Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift`

- **新增**：iOS 端 `EventListDetailSplitContainerView`
- **新增**：macOS 端 `EventListDetailSplitContainerViewMac`
- **机制**：
  - `splitRatio` 表示上方 list 占比（1=仅 list；0.5=上下各半）
  - `setSplitRatio(_:animated:)` 驱动动画（iOS: `UIView.animate`；macOS: `NSAnimationContext` + `animator()`）
  - 分割线用 `dividerLineLayer`（1px）绘制
  - `dividerHandleView` 接 `PanGesture` 做拖拽
  - **未展开时隐藏分割线/手柄**，避免挡住底部交互

```swift
// File: Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift | Class: EventListDetailSplitContainerView
// Func: commonInit / setSplitRatio(_:animated:) / layoutChildren() / handleDividerPan(_:)
final class EventListDetailSplitContainerView: UIView {
    let listView = EventListDrawView()
    let detailView = DetailView()

    private let dividerHandleView = UIView()
    private let dividerLineLayer = CALayer()

    private(set) var splitRatio: CGFloat = 1.0
    var minPaneHeight: CGFloat = 120
    var dividerHandleHeight: CGFloat = 24
    var showTargetRatio: CGFloat = 0.5

    private func commonInit() {
        addSubview(listView)
        addSubview(detailView)
        addSubview(dividerHandleView)
        layer.addSublayer(dividerLineLayer)

        // 初始为“仅列表”：隐藏分割线与拖拽手柄，避免挡住列表底部交互
        dividerHandleView.isHidden = true
        dividerLineLayer.isHidden = true

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleDividerPan(_:)))
        dividerHandleView.addGestureRecognizer(pan)
    }

    func setSplitRatio(_ ratio: CGFloat, animated: Bool) {
        let target: CGFloat = (ratio >= 0.999) ? 1.0 : clampRatio(ratio, containerH: bounds.height)

        if animated {
            if target < 0.999 {
                detailView.isHidden = false
                dividerHandleView.isHidden = false
                dividerLineLayer.isHidden = false
            }
            UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction]) {
                self.splitRatio = target
                self.layoutChildren()
            } completion: { _ in
                self.finishVisibilityAfterLayout()
            }
        } else {
            splitRatio = target
            layoutChildren()
            finishVisibilityAfterLayout()
        }
    }

    @objc private func handleDividerPan(_ gr: UIPanGestureRecognizer) {
        let h = bounds.height
        guard h > 1 else { return }
        // ... 根据 translation(in:) 更新 splitRatio，并实时 layoutChildren() ...
    }
}
```

### 3) 修改 `Thread_Ver_0/EventMap/EventList.swift`

#### 3.1 iOS：`EventListViewiOS` 改为返回分屏容器，并在行点击时触发展开动画

```diff
# File: Thread_Ver_0/EventMap/EventList.swift | Struct: EventListViewiOS | Func: makeUIView(context:) / updateUIView(_:context:)
@@
-    func makeUIView(context: Context) -> EventListDrawView {
-        let view = EventListDrawView()
+    func makeUIView(context: Context) -> EventListDetailSplitContainerView {
+        let container = EventListDetailSplitContainerView()
+        let view = container.listView
@@
-        view.customWidth = width
-        view.customHeight = height
@@
-        view.isMultipleTouchEnabled = true  // 必须允许多点触摸
         view.backgroundColor = .clear
+
+        // 点击行矩形：展开 DetailView（分割线动画上移至中线）
+        view.onRecordRectTap = { [weak container] _, _ in
+            container?.showDetail(animated: true)
+        }
@@
-        return view
+        return container
@@
-    func updateUIView(_ uiView: EventListDrawView, context: Context) {
+    func updateUIView(_ uiView: EventListDetailSplitContainerView, context: Context) {
+        let listView = uiView.listView
@@
+        // 点击行矩形：展开 DetailView（分割线动画上移至中线）
+        listView.onRecordRectTap = { [weak uiView] _, _ in
+            uiView?.showDetail(animated: true)
+        }
@@
-        uiView.setNeedsDisplay()
+        listView.setNeedsDisplay()
```

#### 3.2 iOS：新增 `RowTapOrScrollResponder`，把“行点击”与“滚动”统一在同一个 responder 中

```diff
# File: Thread_Ver_0/EventMap/EventList.swift | Class: RowTapOrScrollResponder | Purpose: Tap vs Scroll
@@
+final class RowTapOrScrollResponder: ScrollResponder {
+    private let beginPoint: CGPoint
+    private let beginIndex: Int?
+    private var hasBecomeScroll: Bool = false
+    private let moveThreshold: CGFloat = 6
+
+    init(beginPoint: CGPoint, scrollView: EventListDrawView) {
+        self.beginPoint = beginPoint
+        self.beginIndex = scrollView.indexAt(point: beginPoint)
+        super.init(lastY: beginPoint.y, scrollView: scrollView)
+    }
+
+    override func handleMove(touch: UITouch, in view: UIView) {
+        let p = touch.location(in: view)
+        if !hasBecomeScroll {
+            let dx = p.x - beginPoint.x
+            let dy = p.y - beginPoint.y
+            if abs(dy) > moveThreshold, abs(dy) > abs(dx) {
+                hasBecomeScroll = true
+            } else {
+                return
+            }
+        }
+        super.handleMove(touch: touch, in: view)
+    }
+
+    override func handleEnd(touch: UITouch) {
+        guard let sv = scrollView else { return }
+        if hasBecomeScroll { super.handleEnd(touch: touch); return }
+
+        let endPoint = touch.location(in: sv)
+        let dx = endPoint.x - beginPoint.x
+        let dy = endPoint.y - beginPoint.y
+        if abs(dx) > moveThreshold || abs(dy) > moveThreshold { return }
+
+        guard let idx = sv.indexAt(point: endPoint) ?? beginIndex else { return }
+        guard idx >= 0, idx < sv.records.count else { return }
+        sv.onRecordRectTap?(idx, sv.records[idx])
+    }
+}
```

#### 3.3 iOS：`touchesBegan` 非圆圈区域从 `ScrollResponder` 切换为 `RowTapOrScrollResponder`

```diff
# File: Thread_Ver_0/EventMap/EventList.swift | Class: EventListDrawView | Func: touchesBegan(_:with:)
@@
-                // 创建滚动响应者
-                let responder = ScrollResponder(
-                    lastY: touchLocation.y,
-                    scrollView: self
-                )
+                // 行矩形点击/滚动二合一：小位移=点击行；超阈值=滚动
+                let responder = RowTapOrScrollResponder(beginPoint: touchLocation, scrollView: self)
                 touchResponders[touch] = responder
@@
-                Debugger.log("📱    → 分配响应者: ScrollResponder")
+                Debugger.log("📱    → 分配响应者: RowTapOrScrollResponder")
```

#### 3.4 macOS：`EventListViewMacOS` 改为返回分屏容器，并把行点击回调接到 `showDetail(animated:)`

```diff
# File: Thread_Ver_0/EventMap/EventList.swift | Struct: EventListViewMacOS | Func: makeNSView(context:) / updateNSView(_:context:)
@@
-    func makeNSView(context: Context) -> EventListDrawViewMac {
-        let view = EventListDrawViewMac()
+    func makeNSView(context: Context) -> EventListDetailSplitContainerViewMac {
+        let container = EventListDetailSplitContainerViewMac()
+        let view = container.listView
@@
-        view.customWidth = width
-        view.customHeight = height
@@
+        // 点击行矩形：展开 DetailView（分割线动画上移至中线）
+        view.onRecordRectTap = { [weak container] _, _ in
+            container?.showDetail(animated: true)
+        }
@@
-        return view
+        return container
@@
-    func updateNSView(_ nsView: EventListDrawViewMac, context: Context) {
+    func updateNSView(_ nsView: EventListDetailSplitContainerViewMac, context: Context) {
+        let listView = nsView.listView
@@
-        nsView.needsDisplay = true
+        listView.needsDisplay = true
```

#### 3.5 macOS：新增 `onRecordRectTap` + mouseUp 小位移判定 click（避免拖拽滚动误触发）

```diff
# File: Thread_Ver_0/EventMap/EventList.swift | Class: EventListDrawViewMac | Func: mouseDown/mouseUp/mouseDragged
@@
+    var onRecordRectTap: ((Int, Record) -> Void)? = nil
+    private var rowTapCandidateIndex: Int? = nil
+    private var rowTapCandidateUUID: String? = nil
+    private var rowTapBeginPoint: CGPoint = .zero
+    private var rowTapHasDragged: Bool = false
+    private let rowTapMoveThreshold: CGFloat = 6
@@
     override func mouseDown(with event: NSEvent) {
         let clickLocation = convert(event.locationInWindow, from: nil)
+        rowTapCandidateIndex = nil
+        rowTapCandidateUUID = nil
+        rowTapHasDragged = false
@@
+        if let hitIndex = indexAt(worldPoint: screenToWorld(clickLocation)),
+           hitIndex >= 0, hitIndex < records.count
+        {
+            rowTapCandidateIndex = hitIndex
+            rowTapCandidateUUID = records[hitIndex].uuid
+            rowTapBeginPoint = clickLocation
+            rowTapHasDragged = false
+        }
@@
     override func mouseUp(with event: NSEvent) {
@@
+        if let idx = rowTapCandidateIndex,
+           !rowTapHasDragged,
+           idx >= 0, idx < records.count,
+           rowTapCandidateUUID == records[idx].uuid
+        {
+            let loc = convert(event.locationInWindow, from: nil)
+            let dx = loc.x - rowTapBeginPoint.x
+            let dy = loc.y - rowTapBeginPoint.y
+            if abs(dx) <= rowTapMoveThreshold && abs(dy) <= rowTapMoveThreshold {
+                onRecordRectTap?(idx, records[idx])
+            }
+        }
@@
     override func mouseDragged(with event: NSEvent) {
+        if rowTapCandidateIndex != nil, !rowTapHasDragged {
+            let loc = convert(event.locationInWindow, from: nil)
+            let dx = loc.x - rowTapBeginPoint.x
+            let dy = loc.y - rowTapBeginPoint.y
+            if abs(dx) > rowTapMoveThreshold || abs(dy) > rowTapMoveThreshold {
+                rowTapHasDragged = true
+            }
+        }
```

## 测试方式（手动）

- **iOS**：
  - 点击任意记录矩形（不要点圆圈）→ 下方出现 `DetailView`，分割线动画到中线
  - 拖动分割线附近 → 上下高度随拖动变化

- **macOS**：
  - 单击任意记录矩形 → 同上
  - 拖拽滚动列表时，不应误触发展开（mouseUp 小位移判定）

## 备注/当前限制

- `DetailView` 当前仅绘制文字 “Detail”，后续可在行点击回调中把 `Record`/UUID 传入 detail 侧用于真正的详情渲染。

## 后续调整（按你的反馈）

- **动画不使用“隐式动画/系统代理 animator”**：
  - iOS：从 `UIView.animate { layoutChildren() }` 改为 `CADisplayLink` 每帧插值推进 `splitRatio`（显式动画）
  - macOS：从 `NSAnimationContext + view.animator()` 改为 `Timer` 每帧插值推进 `splitRatio`（显式动画）
  - 同时对 `dividerLineLayer.frame` 的更新强制 `CATransaction.setDisableActions(true)`，避免 `CALayer` 隐式 actions 介入

```swift
// File: Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift
// Class: EventListDetailSplitContainerView / EventListDetailSplitContainerViewMac
// Func: setSplitRatio(_:animated:) / startRatioAnimation(to:) / tickRatioAnimation
// Note: 显式动画由 splitRatio 插值驱动；不依赖 UIView/NSView 的隐式动画代理
```


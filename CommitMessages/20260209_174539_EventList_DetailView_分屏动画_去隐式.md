20260209_174539_EventList_DetailView_分屏动画_去隐式

## 目标

按你的要求：**分屏展开动画不要用隐藏式（隐式/代理）动画**。

在不改变交互表现（分割线从底部上移到中线、可拖拽）的前提下，把动画实现从：

- iOS：`UIView.animate(...)`
- macOS：`NSAnimationContext + view.animator()`
- CALayer：可能触发的隐式 actions（例如 frame 改动）

改为 **显式插值驱动**：每帧更新 `splitRatio` → 统一走 `layoutChildren()` 重排。

## 修改前 vs 修改后（行为）

- **修改前**：
  - iOS：`setSplitRatio(animated: true)` 通过 `UIView.animate` 隐式插值布局变化。
  - macOS：`setSplitRatio(animated: true)` 通过 `NSAnimationContext` + `animator().frame` 隐式插值视图 frame。
  - `dividerLineLayer.frame` 的更新在部分路径依赖隐式 actions 的默认行为（虽然之前 macOS 分支里多数时候已禁用 actions）。

- **修改后**：
  - iOS：用 `CADisplayLink` **每帧**插值推进 `splitRatio`（显式动画）。
  - macOS：用 `Timer(60fps)` **每帧**插值推进 `splitRatio`（显式动画）。
  - `dividerLineLayer.frame` 更新统一 `CATransaction.setDisableActions(true)`，**强制禁用 CALayer 隐式动画**。
  - 用户拖拽分割线开始时，会 `stopRatioAnimation()`，避免“动画与拖拽抢写 splitRatio”。

## 关键实现点（根因/机制）

- **显式动画的“单一真源”**：`splitRatio`
  - 动画只负责在时间轴上插值出 ratio；
  - 布局只负责根据 ratio 重排三个元素：`listView / detailView / divider(handle+line)`；
  - 这样可以避免系统隐式动画导致的不可控插值/合成。

- **缓动函数**：`smoothstep`（\(3t^2 - 2t^3\)）
  - 简单、可控、无需依赖系统 timingFunction。

## 代码变更（按文件，摘录关键片段）

### 1) `Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift`（iOS：隐式 → 显式）

```diff
# File: Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift
# Class: EventListDetailSplitContainerView | Func: setSplitRatio(_:animated:)
@@
-        if animated {
-            UIView.animate(
-                withDuration: 0.28,
-                delay: 0,
-                options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
-                animations: { [weak self] in
-                    guard let self else { return }
-                    self.splitRatio = target
-                    self.layoutChildren()
-                },
-                completion: { [weak self] _ in
-                    guard let self else { return }
-                    self.finishVisibilityAfterLayout()
-                }
-            )
-        } else {
+        if animated {
+            // 显式动画：displayLink 每帧推进 splitRatio
+            startRatioAnimation(to: target)
+        } else {
+            stopRatioAnimation()
             splitRatio = target
             layoutChildren()
             finishVisibilityAfterLayout()
         }
```

```swift
// File: Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift
// Class: EventListDetailSplitContainerView | Func: startRatioAnimation(to:) / handleRatioDisplayLink(_:)
// Note: 显式动画（不依赖 UIView.animate 的隐式插值）
private func startRatioAnimation(to target: CGFloat) {
    stopRatioAnimation()
    ratioAnimFrom = splitRatio
    ratioAnimTo = target
    ratioAnimStartTime = CACurrentMediaTime()

    let dl = CADisplayLink(target: self, selector: #selector(handleRatioDisplayLink(_:)))
    dl.add(to: .main, forMode: .common)
    ratioDisplayLink = dl
}
```

### 2) `Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift`（macOS：隐式 → 显式）

```diff
# File: Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift
# Class: EventListDetailSplitContainerViewMac | Func: setSplitRatio(_:animated:)
@@
-        if animated {
-            NSAnimationContext.runAnimationGroup { ctx in
-                ctx.duration = 0.28
-                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
-                self.splitRatio = target
-                self.layoutChildren(animated: true)
-            } completionHandler: {
-                self.finishVisibilityAfterLayout()
-            }
-        } else {
+        if animated {
+            // 显式动画：timer 每帧推进 splitRatio（避免 NSView.animator）
+            startRatioAnimation(to: target)
+        } else {
+            stopRatioAnimation()
             splitRatio = target
-            layoutChildren(animated: false)
+            layoutChildren()
             finishVisibilityAfterLayout()
         }
```

```swift
// File: Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift
// Class: EventListDetailSplitContainerViewMac | Func: startRatioAnimation(to:) / tickRatioAnimation()
// Note: 显式动画（不依赖 NSAnimationContext + animator()）
private func startRatioAnimation(to target: CGFloat) {
    stopRatioAnimation()
    ratioAnimFrom = splitRatio
    ratioAnimTo = target
    ratioAnimStartTime = CACurrentMediaTime()

    let step: TimeInterval = 1.0 / 60.0
    ratioTimer = Timer.scheduledTimer(withTimeInterval: step, repeats: true) { [weak self] _ in
        self?.tickRatioAnimation()
    }
    RunLoop.main.add(ratioTimer!, forMode: .common)
}
```

### 3) `dividerLineLayer`：强制禁用 CALayer 隐式 actions

```swift
// File: Thread_Ver_0/EventMap/EventListDetailSplitContainer.swift
// Class: EventListDetailSplitContainerView / EventListDetailSplitContainerViewMac
// Func: layoutChildren()
CATransaction.begin()
CATransaction.setDisableActions(true)
dividerLineLayer.frame = CGRect(x: 0, y: dividerY - lineH / 2, width: w, height: lineH)
CATransaction.commit()
```

## 验证方式（手动）

- 点击任意记录矩形（非圆圈）→ 分割线从底部显式动画到中线（50/50）→ 下方显示 “Detail”
- 动画过程中拖拽分割线 → 动画停止，进入拖拽控制（不抢写、不抖动）


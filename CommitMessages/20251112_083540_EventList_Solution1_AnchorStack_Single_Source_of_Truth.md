## EventList: 方案1实施——栈唯一驱动锚定 / Solution 1 Applied — Anchor Stack as Single Source of Truth

Date: 2025-11-12 08:35:40

### 背景 / Background

- 结束连线后选中行不悬浮的根因：旧的触点清理逻辑在 popLinking 后继续清空 anchoredEdge，覆盖了栈意图。
- 方案1：锚定仅由 `anchorStack` 驱动，删除/禁用直接写 `anchoredIndex/anchoredEdge` 的遗留代码。

### 变更 / Changes

```diff
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Function: touchesBegan(_:with:)
- // 如果目前没有锚定项，则将当前圆圈对应的行设为锚定目标
- if anchoredIndex == nil {
-     anchoredIndex = tappedIndex
-     anchoredEdge = .none
-     setNeedsDisplay()
-     Debugger.log("📌 设定锚定行: #\(tappedIndex)")
- }
+ // 栈模式：不直接操作 anchoredIndex，这里由 pushLinking 控制

// Function: touchesEnded(_:with:)
- if let circleResponder = responder as? CircleResponder,
-    let aIndex = anchoredIndex,
-    circleResponder.circleIndex == aIndex {
-    if let another = touchResponders.values.compactMap({ $0 as? CircleResponder }).first {
-        anchoredIndex = another.circleIndex
-        anchoredEdge = .none
-        Debugger.log("📌 切换锚定行: #\(another.circleIndex)")
-    } else {
-        anchoredIndex = nil
-        anchoredEdge = .none
-        Debugger.log("📌 清除锚定行")
-    }
-    setNeedsDisplay()
- }
+ // 栈模式：触点结束不直接切换/清除锚定，交由 anchorStack 决定

// Function: touchesCancelled(_:with:)
- // 同 touchesEnded 的逻辑（移除）
+ // 栈模式：取消触点不直接切换/清除锚定
```

### 效果 / Effect

- 出栈(popLinking)后，`updateAnchoringFromStack` 的“保持 edge=top/bottom”不再被覆盖；蓝色选中状态恢复悬浮。
- 锚定的唯一事实来源为 `anchorStack`，避免竞态和双写。

### 验证 / Validation

- 用例：选中行悬浮 → 进入连线（保持悬浮，黄）→ 松手（恢复蓝且继续悬浮）→ 取消选中（锚定清除）。
- 可在 draw(_:) 开头输出：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
Debugger.log("[Draw] anchoredIndex=\(String(describing: anchoredIndex)) edge=\(anchoredEdge) stackTop=\(anchorStack.last?.index ?? -1)")
```

### 后续 / Next

- 如需在“切换到另一个仍按住的圆圈”时即时更换锚定，可改为：在相关分支使用栈操作（例如 pushLinking(new) / popLinking(old) 或引入第三层类型）。

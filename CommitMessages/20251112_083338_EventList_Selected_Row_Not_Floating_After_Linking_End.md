## EventList: 结束连线后选中行不悬浮的原因与方案 / Selected Row Not Floating After Linking Ends

Date: 2025-11-12 08:33:38

### 问题描述 / Problem

- 现象：结束“连线状态”（绿圈）后，行恢复为蓝色“选中状态”，但不再贴靠悬浮。
- 复现场景：
  1) 红圈选中某行（蓝色）→ 滚动到该行贴靠悬浮；
  2) 绿圈进入连线（黄色），保持悬浮；
  3) 松手退出连线后，该行变为蓝色但不再悬浮。

### 关键日志 / Key Logs

```
🔍 updateAnchoringFromStack(reason:) - 📌 锚定保持 idx=#177 edge=top 原因: 连线出栈
```

说明：出栈(popLinking)时栈逻辑判断为“保持 edge=top”，但最终仍未悬浮。

### 根因分析 / Root Cause

- 同一次 touchesEnded 流程中，存在“旧的触点结束清理”逻辑在后续执行：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesEnded(_:with:)
// Purpose: Legacy cleanup may clear anchoring regardless of stack intent.
if let circleResponder = responder as? CircleResponder,
   let aIndex = anchoredIndex,
   circleResponder.circleIndex == aIndex {
    if let another = touchResponders.values.compactMap({ $0 as? CircleResponder }).first {
        anchoredIndex = another.circleIndex
        anchoredEdge = .none
        Debugger.log("📌 切换锚定行: #\(another.circleIndex)")
    } else {
        anchoredIndex = nil
        anchoredEdge = .none
        Debugger.log("📌 清除锚定行")
    }
    setNeedsDisplay()
}
```

- 在 popLinking 之后，updateAnchoringFromStack 已“保持 edge=top”；但这段后续清理会在没有其他 CircleResponder 时将 anchoredIndex/anchoredEdge 清空，导致 draw(_:) 时不再走“悬浮绘制”。
- 本质是“状态栈的锚定意图”和“旧触点清理”并存，后者覆盖了前者。

### 解决方案 / Solutions

1) 仅用栈驱动锚定（推荐，最干净）
   - 删除或禁用上述基于 CircleResponder 的锚定清理逻辑。
   - 所有锚定切换只通过 push*/pop*/updateAnchoringFromStack 完成。
   - 优点：单一事实来源，无竞态；逻辑清晰。
   - 风险：若其他手势场景也依赖这段清理，需要一并迁移到栈模型。

2) 条件化清理（温和过渡）
   - 在清理前判断：
     - 若 anchorStack.isEmpty → 允许清理；
     - 若 anchorStack 顶层 index 与 aIndex 不一致 → 允许切换；
     - 否则 → 跳过清理，尊重栈意图。
   - 优点：改动小；与栈并存。
   - 风险：仍有两处写入点，后续演进需持续同步策略。

3) 事后统一（最小热补丁）
   - 保留清理代码，但在其之后立即调用 `updateAnchoringFromStack(reason: "触点结束后同步")`，让栈重新写回 anchoredIndex/anchoredEdge。
   - 优点：侵入最小；快速止血。
   - 风险：仍可能在复杂场景下出现闪烁，因为 edge 先被清空再恢复。

4) “硬清理”开关（策略增强）
   - 引入显式“硬清理”标志，仅当用户明确取消选中时才真正清理底层锚定；纯触点结束不触发硬清理。
   - 优点：语义更贴近用户意图。
   - 风险：需要在多个入口设置该标志，略增复杂度。

### 建议 / Recommendation

- 采用方案 1：锚定完全由 anchorStack 驱动，将旧清理逻辑迁出或改写为栈操作（例如 popSelected/popLinking）。
- 若需快速缓解，可先用方案 3，在清理后调用 updateAnchoringFromStack，随后逐步过渡至方案 1/2。

### 可选验证 / Optional Verification

- 在 draw(_:) 开头打印：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
// Purpose: Verify anchored state vs stack top before painting.
Debugger.log("[Draw] anchoredIndex=\(String(describing: anchoredIndex)) edge=\(anchoredEdge) stackTop=\(anchorStack.last?.index ?? -1)")
```

- 若日志显示 edge=.none 但 stackTop == anchoredIndex，则可确认是“后续清理覆盖”导致不悬浮。

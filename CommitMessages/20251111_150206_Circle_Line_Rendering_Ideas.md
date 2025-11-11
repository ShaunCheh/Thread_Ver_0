# 20251111_150206 绿色圆圈触摸连线实现思路

## 思路概述
1. **扩展 CircleResponder 状态**：在响应者中记录 `UITouch`（弱引用）与最近一次 touch 坐标，`handleMove` 时更新并通知宿主视图重绘，保持每个触摸逻辑封装。
2. **集中渲染管理**：在 `EventListDrawView` 维护 `[UITouch: CircleLineState]`。`touchesBegan` 创建条目，存储锁定索引、圆心缓存、当前 touch 位置；`handleMove`/滚动更新位置并 `setNeedsDisplay()`。
3. **绘制流程**：`draw(_:)` 完成记录与圆圈渲染后，遍历激活的 line state，重新计算圆心（含 `contentOffset`），再与 touch 坐标连线，可使用虚线或透明度提示。
4. **滚动联动**：`contentOffset` 变化时重新计算所有圆心 anch or；实现 `updateLineAnchors()` 在滚动 setter 中调用，确保列表滚动或其他手指拖动时连线位置同步。
5. **生命周期管理**：`touchesEnded/Cancelled` 移除对应状态，立即取消连线；可在圆圈滚出屏幕时裁剪或淡出，避免漂浮线段。
6. **性能考量**：每帧绘制少量线段开销很小，只需避免过度 `setNeedsDisplay()` 调用，可在位置实际变化时再触发重绘。

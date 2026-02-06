---
name: EventList 虚拟化优化
overview: 将当前按行绘制的 O(N) 线性扫描虚拟化，升级为基于 displayBaseMinY 的二分定位 O(logN+V) 可见区间渲染，显著降低滚到很深位置时的每帧 CPU 开销。
todos:
  - id: worldlist-binary-range
    content: 在 `Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift` 为 `drawVisibleItems(...)` 增加二分定位可见区间 helper，并改为只遍历可见 range（O(logN+V)）。
    status: pending
  - id: stats-and-constants
    content: 调整 `skippedCount` 计算为窗口外 item 数；如需要，预留 overscan 常量但默认关闭，确保输出不变。
    status: pending
  - id: optional-visibleIndices
    content: （可选）优化 `Thread_Ver_0/EventMap/EventList.swift` 的 `calculateVisibleIndices()`（iOS/macOS）以复用同样的可见 range 逻辑，避免调试日志路径的 O(N) 扫描。
    status: pending
---

# EventList 虚拟化（virtualization）性能优化方案

## 目标

- 把 `EventListCanvasWorldList.drawVisibleItems(...)` 当前“从第 0 行线性扫到 bottomWorld 才 break”的虚拟化循环，从 **O(N)** 降到 **O(logN + V)**（V=可见行数）。
- 保持绘制结果不变（只是减少不必要的遍历/计算）。

## 现状与瓶颈（根因）

- 可见行渲染在 [`Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift`](Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift) 的 `static func drawVisibleItems(...)`。
- 当前实现会对大量 offscreen item 仍做 `indentX` / `CGRect` 计算，然后用
- `if itemRect.minY > bottomWorld { break }`
- `guard itemRect.maxY >= topWorld ... else { skippedCount += 1; continue }`
来跳过绘制。
- 当滚动到很深位置时，**每帧扫描成本随 N 增长**，是主要 CPU 开销来源。

## 方案（核心改动）

- 在 `EventListCanvasWorldList` 内新增私有 helper：
- **`visibleRange(topWorld:bottomWorld:displayItems:displayBaseMinY:dateHeaderHeight:) -> Range<Int>`**
- 使用 `displayBaseMinY` 单调递增特性做两次二分：
- `start`: 第一个满足 `baseMinY[i] + height(i) >= topWorld`
- `end`: 第一个满足 `baseMinY[i] > bottomWorld`
- `drawVisibleItems(...)` 只遍历 `start..<end`，不再从 0 扫描。
- 将 `indentX`/`itemRect.x` 的计算放在范围循环内（避免对 offscreen item 的额外计算）。
- `skippedCount` 语义调整为“窗口外 item 数”：`start + (count - end)`（用于继续输出虚拟化统计；不影响绘制）。

## 可选增强（不影响主收益）

- **overscan**：在 range 计算时加可配置 margin（例如 0.5~1 屏高度的 world 值），减少边界抖动；默认先不开，确保输出严格一致。
- 将 [`Thread_Ver_0/EventMap/EventList.swift`](Thread_Ver_0/EventMap/EventList.swift) 的 `calculateVisibleIndices()`（iOS/macOS）改为复用同一套 range 逻辑，避免在调试日志开启时额外 O(N) 扫描。

## 验证点

- 大数据量（例如几千/上万 records）滚动到很深位置：帧率/CPU 占用显著改善。
- 视觉一致：日期 header、record 行、pinned/anchored 行不重复绘制；虚拟化裁剪与之前一致。
- 统计一致性：`visibleCount` 仍为实际绘制行数；`skippedCount` 反映窗口外行数。
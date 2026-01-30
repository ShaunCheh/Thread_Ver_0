# 20260130_142415_EventList_TopBarFixed_And_PinnedThreshold_BarBottomPlusGap12

## 背景与目标

本次修改的目标是：

- **顶部栏目（`EventListHudBar`）固定在屏幕上方**，不再随顶部 pinned（冻结）区域变化而下移。
- **“方块悬停/固定到顶部”的边界判定改为顶部栏目底部**，并额外留出 **12pt gap**，避免 pinned 内容被顶部栏目遮挡。

对应需求口径：

- “方块悬停的边界判定，改成顶部栏目的底部。也就是顶部栏目是固定在上方的”
- “gap12”

## 修改前：行为与问题

### 1) 顶部栏目会“避让 pinned 冻结区”

修改前，顶部栏目 y 位置取 `safeInsets.top + 8` 和 `topFrozenBottomY + 8` 的最大值，导致：

- pinned 顶部堆叠变化（行数增减）时，顶部栏目会随之上下移动；
- 同时 pinned 的判定/绘制又受顶部栏目影响，会形成**循环依赖**风险（栏目避让 pinned，pinned 又要避让栏目）。

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// Function: draw(context:input:)
// Before: 方案A 避让顶部冻结区（栏目会随着 pinned 变化而下移）
let topAvoidY = max(input.safeInsets.top + 8, input.topFrozenBottomY + 8)
```

### 2) 顶部悬停/固定的边界使用 `edgePadding`

修改前，顶部 pinned 的“世界坐标阈值”以 `contentOffset + edgePadding` 为基准，导致：

- 顶部栏目是屏幕坐标固定绘制，但 pinned 的阈值不认识“顶部栏目高度”，可能出现 pinned 内容进入顶部栏目覆盖区域。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: computePinnedTopCandidates()
// Before: 顶部悬停阈值 = contentOffset + edgePadding
let topY = contentOffset + edgePadding
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateAnchorPinning(oldOffset:newOffset:)
// Before: 顶部动态边界 = newOffset + edgePadding + stackHeight
let topEdge = newOffset + edgePadding + CGFloat(pinnedTopIndices.count) * stride
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: anchoredPinnedRect(in:recordIndex:)
// Before: anchored/top 的 y = contentOffset + edgePadding (+ stack)
pinnedMinY = contentOffset + edgePadding
// 或：
pinnedMinY = contentOffset + edgePadding + CGFloat(pinnedTopIndices.count) * stride
```

## 修改后：行为与实现

### 1) 顶部栏目 y 固定：`safeTop + 8`

将顶部栏目 y 改为固定值，**不再依赖 pinned 冻结区**，消除栏目与 pinned 的循环依赖。

```swift
// File: Thread_Ver_0/EventMap/EventListHudBar.swift
// Function: draw(context:input:)
// After: 顶部栏目固定在安全区下方 8pt（不再避让 pinned）
let topAvoidY = input.safeInsets.top + 8
```

### 2) 新增统一阈值：顶部栏目底部 + 12pt（换算到世界坐标）

在 iOS `EventListDrawView` 中新增 helper，计算顶部悬停/固定区域的世界坐标起点：

- 顶部栏目使用 **方案1**：baseSize = `520×32`，在窄屏时 `scaleDown`；
- 因为 pinned 判定用世界坐标，所以需要把“栏目底部 + gap12（屏幕坐标）”换算成世界坐标：
  - \(yWorld = offset + yScreen / zoomScale\)

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: topPinnedBaseYWorld(offset:)
// After: 顶部悬停/顶部堆叠起点（世界坐标）= 栏目底部 + gap12（屏幕坐标换算）
private func topPinnedBaseYWorld(offset: CGFloat) -> CGFloat {
    let barTopScreen: CGFloat = safeAreaInsets.top + 8
    let baseW: CGFloat = 520
    let availableW = max(0, (bounds.width - safeAreaInsets.left - safeAreaInsets.right - 24))
    let scaleFactor = min(1, availableW / max(1, baseW))
    let barHeightScreen: CGFloat = 32 * scaleFactor
    let gapScreen: CGFloat = 12
    let barBottomPlusGapScreen = barTopScreen + barHeightScreen + gapScreen
    return offset + barBottomPlusGapScreen / max(zoomScale, 0.0001)
}
```

### 3) 替换所有“顶部判定/顶部固定位置”的 `edgePadding` 阈值

把顶部相关的阈值/固定位置统一改为 `topPinnedBaseYWorld(...)`：

- `computePinnedTopCandidates()`：顶部候选判定阈值
- `updateAnchorPinning(...)`：锚定行顶部边界（考虑 stack）
- `anchoredPinnedRect(...)`（top）：锚定行固定到顶部的绘制 y
- `anchoredPinnedRect(... stackOffset)`：顶部堆叠绘制 y

示例（computePinnedTopCandidates）：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: computePinnedTopCandidates()
// After: 顶部悬停阈值 = 栏目底部 + gap12（世界坐标）
let topY = topPinnedBaseYWorld(offset: contentOffset)
```

示例（updateAnchorPinning）：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: updateAnchorPinning(oldOffset:newOffset:)
// After: 顶部动态边界 = 栏目底部 + gap12 + stackHeight
let topEdge = topPinnedBaseYWorld(offset: newOffset) + CGFloat(pinnedTopIndices.count) * stride
```

示例（anchoredPinnedRect / 顶部 stack）：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: anchoredPinnedRect(in:recordIndex:)
// After: 顶部固定 y 从 edgePadding 改为 topPinnedBaseYWorld(...)
pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
// 或（有 stack 时）：
pinnedMinY = topPinnedBaseYWorld(offset: contentOffset) + CGFloat(pinnedTopIndices.count) * stride
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: anchoredPinnedRect(in:recordIndex:stackOffset:)
// After: 顶部堆叠起点同样改为 topPinnedBaseYWorld(...)
let pinnedMinY = topPinnedBaseYWorld(offset: contentOffset)
    + CGFloat(stackOffset) * (EventEntity.itemHeight + EventEntity.itemSpacing)
```

## 结果验证点（手工）

- **顶部栏目**：滚动/缩放/顶部 pinned 行数变化时，栏目始终固定在 `safeTop + 8`。
- **顶部 pinned**：当选中行（或锚定行）顶端悬停时，其 y 会落在栏目底部以下，并额外留出 12pt。
- **窄屏**：栏目发生 `scaleDown` 时，`topPinnedBaseYWorld` 使用同一 `scaleFactor`，阈值随之变小，保持一致性。


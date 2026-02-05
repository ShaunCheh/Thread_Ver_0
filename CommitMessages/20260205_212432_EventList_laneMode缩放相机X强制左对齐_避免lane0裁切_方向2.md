20260205_212432

## 背景/问题
在上一步“纯相机露出 lane panel（方向1/方案A）”中：
- 泳道线被放进 **world 的负 X 区域**（`lanePanelShiftW`），并且 laneMode 下允许相机 `offsetX < 0`；
- pinch 缩放仍保持 **手指锚点不跳**（`setZoomScaleKeepingAnchor` 用 `anchorWorld/anchorScreen` 反推 offsetX）。

你贴的日志暴露了两个“第一个泳道缩进绘制有问题”的根因：
- **lane0 会被裁切**：刚进入缩小时，pinch 锚点推导出的 `offsetX` 还不够负，导致 `lane0` 的 screenX < 0，被 viewport 的 clip 裁掉。
- **lane0/1 间距被压扁**：laneX 为防裁切做了 `max(laneMinX, raw)` 的 clamp，`lane0` 往右被顶到 `laneMinX`，而 `lane1` 的 raw 恰好接近 `laneMinX`，会出现 `sepTo2ndPx≈0` 的“重叠”观感。

因此选用你指定的 **方向2**：缩放<100% 且缩进生效时，相机 **X 强制左对齐**，确保 lane0 必定可见；并移除 laneX clamp，让泳道间距由缩进几何决定，不再被压扁。

---

## 目标（方向2）
- **laneMode 下缩放时**：相机 `contentOffsetX` 直接贴到“最左边界 minX”，保证 lane0 节点圆点不被裁切。
- **laneMode 下泳道间距**：lane0/1 的屏幕间距应接近 `IndentRuntime` 的 `indentPxPerLevel`（不再出现 `sepTo2ndPx≈0`）。
- **副作用（预期内）**：pinch/magnify 缩放的 **X 不再保持锚点稳定**（横向可能跳动），换取“缩小必露出泳道区域”。

---

## 1) iOS：缩放时相机 X 强制左对齐（laneModeMinOffsetX）

### 修改前（方向1：pinch 保持锚点，minX 仅为 -gapW）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func setZoomScaleKeepingAnchor(_:anchorScreen:anchorWorld:)
zoomScale = max(0.0001, newScale)
contentOffsetX = anchorWorld.x - anchorScreen.x / zoomScale
contentOffset = anchorWorld.y - anchorScreen.y / zoomScale
clampOffsetsToBounds()
```

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func clampOffsetsToBounds()
let perLevelW = indentWorldPerLevel()
let laneMode = (zoomScale < 0.999 && perLevelW > 0.0001)
branch = laneMode ? "clampLaneReveal" : "clampLeft"
let minX: CGFloat = laneMode ? -laneToCardGapWorld() : 0
let maxX: CGFloat = max(0, contentWorldW - viewportWorldW)
contentOffsetX = max(minX, min(contentOffsetX, maxX))
```

### 修改后（方向2：laneMode 下缩放强制 X=minX）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func laneModeMinOffsetX()
// 目的：保证 lane0 节点圆点 left edge 不被 clip（minCenterPx = nodeRadiusPx + edgePaddingPx = 3px）
private func laneModeMinOffsetX() -> CGFloat {
    let perLevelW = indentWorldPerLevel()
    let laneMode = (zoomScale < 0.999 && perLevelW > 0.0001)
    guard laneMode else { return 0 }

    let s = max(zoomScale, 0.0001)
    let nodeRadiusPx: CGFloat = 2.5
    let edgePaddingPx: CGFloat = 0.5
    let minCenterPx: CGFloat = nodeRadiusPx + edgePaddingPx
    let minCenterW: CGFloat = minCenterPx / s

    // lane panel 的 lane0 world-x（与 draw(_:) lane block 保持一致）
    let gapW = laneToCardGapWorld()
    let lanePanelShiftW = gapW
    let baseLeftW: CGFloat = 12
    let lane0RawX: CGFloat = baseLeftW - gapW - lanePanelShiftW

    // (lane0RawX - offsetX) * scale >= minCenterPx  =>  offsetX <= lane0RawX - minCenterPx/scale
    return lane0RawX - minCenterW
}
```

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func setZoomScaleKeepingAnchor(_:anchorScreen:anchorWorld:)
zoomScale = max(0.0001, newScale)

// 方向2：laneMode 下缩放强制 X 左对齐（牺牲 pinch 的 X 锚点稳定性）
let minX = laneModeMinOffsetX()
if minX < -0.0001 {
    contentOffsetX = minX
} else {
    contentOffsetX = anchorWorld.x - anchorScreen.x / zoomScale
}

contentOffset = anchorWorld.y - anchorScreen.y / zoomScale
clampOffsetsToBounds()
```

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func clampOffsetsToBounds()
let minX: CGFloat = laneModeMinOffsetX()
let laneMode = minX < -0.0001
branch = laneMode ? "clampLaneLeftAlign" : "clampLeft"
let maxX: CGFloat = max(0, contentWorldW - viewportWorldW)
contentOffsetX = max(minX, min(contentOffsetX, maxX))
```

---

## 2) iOS：laneX 去 clamp，避免 lane0/1 间距被压扁

### 修改前（方向1：laneX = max(laneMinX, raw)）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawView.draw(_:) lane block -> func laneX(for:)
let gapW = laneToCardGapWorld()
let lanePanelShiftW = gapW
let minVisibleMarginPx: CGFloat = 3.0
let minVisibleMarginW: CGFloat = minVisibleMarginPx / s

func laneX(for threadUUID: String) -> CGFloat? {
    guard let lvl = levelByThreadUUID[threadUUID] else { return nil }
    let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
    let laneMinX = drawingBounds.minX - lanePanelShiftW + minVisibleMarginW
    return max(laneMinX, raw)
}
```

### 修改后（方向2：laneX 只返回 raw；可见性由相机 minX 保证）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawView.draw(_:) lane block -> func laneX(for:)
let gapW = laneToCardGapWorld()
let lanePanelShiftW = gapW
// 方向2：lane0 不裁切由“缩放时相机强制左对齐（laneModeMinOffsetX）”保证，
// 因此 laneX 不再做 clamp（避免 lane0/1 间距被压扁导致视觉重叠）。

func laneX(for threadUUID: String) -> CGFloat? {
    guard let lvl = levelByThreadUUID[threadUUID] else { return nil }
    let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
    return raw
}
```

---

## 3) iOS：LaneDiag 日志语义更新（从“laneMinX clamp”转为“camX/minX 解释裁切”）

### 修改前（方向1：日志里输出 laneMinX，且 laneX/sep 都基于 clamp 后的值）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawView.draw(_:) lane diag log
// ... laneMinX / firstX = max(laneMinX, firstRaw) / sepToSecond 基于 clamp ...
Debugger.log("... laneMinX=... laneX=... raw=... sepTo2ndPx=...")
```

### 修改后（方向2：日志输出 camX/minX/firstScreenX，sepTo2ndPx 直接用 raw 差值）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawView.draw(_:) lane diag log
let camX = contentOffsetX
let minX = laneModeMinOffsetX()
let firstScreenX: CGFloat = (firstX - camX) * zoomScale

Debugger.log(
  "🛣️ LaneDiag(iOS) | ... | camX=... minX=... firstScreenX=... | ... sepTo2ndPx=..."
)
```

---

## 4) macOS：同样实现“缩放强制左对齐 + laneX 去 clamp”

### 修改后关键点（与 iOS 同语义）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawViewMac.laneModeMinOffsetX()
// EventListDrawViewMac.setZoomScaleKeepingAnchor(_:anchorScreen:anchorWorld:)
// EventListDrawViewMac.clampOffsetsToBounds()
// 说明：magnify(with:) 与缩放回弹都会走 setZoomScaleKeepingAnchor，因此 macOS 也会在 laneMode 下强制 X 左对齐。
```

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawViewMac.draw(_:) lane block -> func laneX(for:)
func laneX(for threadUUID: String) -> CGFloat? {
    guard let lvl = levelByThreadUUID[threadUUID] else { return nil }
    let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
    return raw
}
```

---

## 行为变化总结（你可以用日志验证）
- **缩放刚开始（例如 scale≈0.97）**：`onCameraChanged` 的 `offsetX` 会被压到 `laneModeMinOffsetX()`（更负），`lane0` 的 `firstScreenX` 应 >= ~3px，不再被裁切。
- **lane0/1 分离**：`LaneDiag` 的 `sepTo2ndPx` 将更接近 `IndentRuntime` 的 `indentPxPerLevel`，不再出现 `0.01px` 级别重叠。
- **副作用（预期内）**：pinch/magnify 缩放时，X 方向不再保持锚点稳定（横向可能跳）。本次选择的是“保证必露出泳道”优先。


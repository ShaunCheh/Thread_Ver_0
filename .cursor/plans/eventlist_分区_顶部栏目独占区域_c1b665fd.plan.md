---
name: EventList_分区_顶部栏目独占区域
overview: 将顶部栏目（HUD）与列表绘制/命中区域做“屏幕分区”：栏目占用固定上方区域，列表实际绘制区域从栏目底边开始，并对列表绘制严格裁剪，确保两者不重叠；同时统一所有视口高度/坐标换算/吸顶阈值基于列表视口，避免硬编码。
todos:
  - id: add-viewport-rect-helpers
    content: 在 iOS/macOS 的 EventList 视图中新增“列表视口”screen-rect 计算：listViewportTopYScreen=barTop+barHeight、listViewportRect、listViewportScreenSize，并统一 barHeight 取值来源（与 HUD 的 barSize.height 一致）。
    status: pending
  - id: partition-draw-clip-transform
    content: 修改 iOS/macOS draw：先画 HUD（screen-space），再对列表区域做 clip，并在进入世界坐标前先 translate 到 listViewportTop，再 scale+translate(world)；同时 drawingBounds/虚拟化窗口/totalHeight 计算使用 listViewport 尺寸。
    status: pending
  - id: fix-hit-test-coordinate-mapping
    content: 调整屏幕点到世界点的换算：列表相关 screenToWorld 需要减去 listViewportTop（仅 y）；确保所有列表命中（圆圈/卡片/连线等）使用同一换算，HUD 命中保持不变。
    status: pending
  - id: fix-top-pinned-threshold
    content: 移除 topPinnedBaseYWorld 对“barTop+barHeight(+gap)”的硬编码依赖；改为 offset + edgePadding（与列表内容起始一致），使吸顶边界在分区后正确落在列表区域顶部并保持内边距。
    status: pending
  - id: audit-call-sites
    content: 全局梳理所有使用 viewportScreenSize/viewportWorldSize/drawingBounds/screenToWorld 的调用点（iOS+macOS），确保都基于 listViewport（而非整块 bounds），并修正文档注释中仍写 32pt 的旧描述。
    status: pending
  - id: manual-verify
    content: 手工验证：列表不会绘制到栏目区域；滚动/缩放/水平画板平移正常；Thread/Type dropdown overlay 可覆盖到列表区域且可命中；Pinned/Anchor 阈值以栏目底边为上界；iOS/macOS 行为一致。
    status: pending
---

# EventList 分区：顶部栏目独占区域，列表从栏目底边开始

## 目标与约束

- **目标**：实现你画的分区效果：顶部栏目占用独立上方区域；列表“实际绘制区域”的上边界为**栏目外框底边（0 间距）**；列表绘制严格裁剪，保证不会画到栏目区域。
- **约束**：保持现有自绘 HUD / dropdown / 横向滚动 / 按下态语义不退化；iOS 与 macOS 一致；避免新增“硬编码高度/间距”导致未来扩展困难。

## 当前代码关键点（用于对照）

- 目前视口高度与坐标换算仍以整块 `bounds/customHeight` 为准：
```560:617:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
private func viewportScreenSize() -> CGSize {
    CGSize(width: customWidth ?? bounds.width, height: customHeight ?? bounds.height)
}

private func screenToWorld(_ p: CGPoint) -> CGPoint {
    let s = max(zoomScale, 0.0001)
    return CGPoint(x: contentOffsetX + p.x / s, y: contentOffset + p.y / s)
}

private func clampOffsetsToBounds() {
    let maxOffsetY = max(0, calculateTotalHeight() - viewportWorldSize().height)
    // ...
}
```

- iOS/macOS draw 对 `drawingBounds` 直接 clip 整个 view，然后进入世界坐标绘制：
```2781:2801:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
override func draw(_ rect: CGRect) {
    // drawingBounds = (0,0,w,h) using bounds/customHeight
    context.saveGState()
    context.clip(to: drawingBounds)

    let topWorld = contentOffset
    let bottomWorld = contentOffset + viewportWorldSize().height

    context.saveGState()
    context.scaleBy(x: zoomScale, y: zoomScale)
    context.translateBy(x: -contentOffsetX, y: -contentOffset)
    // ... draw list ...
}
```

- 吸顶阈值目前仍依赖“栏目高度”硬编码（历史上写 32/含 gap），这在分区后需要去除：
```1072:1081:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
private func topPinnedBaseYWorld(offset: CGFloat) -> CGFloat {
    let barTopScreen: CGFloat = safeAreaInsets.top + 8
    let barHeightScreen: CGFloat = 32
    let gapScreen: CGFloat = 12
    let barBottomPlusGapScreen = barTopScreen + barHeightScreen + gapScreen
    return offset + barBottomPlusGapScreen / max(zoomScale, 0.0001)
}
```


## 实施方案（单 View 分区，未来可扩展）

### 1) 引入“分区几何”作为单一真源

在 iOS/macOS `EventList` 原生 view 内新增一组 helper：

- `hudBarTopYScreen`（`safeArea.top + 8`）
- `hudBarHeightScreen`（直接使用 HUD `barSize.height` 的同一来源，当前为 40）
- `listViewportTopYScreen = hudBarTopYScreen + hudBarHeightScreen`
- `listViewportScreenRect = CGRect(x: 0, y: listTop, width: boundsW, height: boundsH - listTop)`
- `listViewportScreenSize/WorldSize`：所有滚动边界、虚拟化窗口、命中换算统一走它

这样未来要加第二条工具栏/侧栏，只需要叠加分区高度即可。

### 2) draw 分两段：先画栏目，再画列表（列表严格裁剪且坐标原点下移）

对 iOS/macOS 的 `draw`：

- **先**调用现有 `drawHUDScreenSpace`（screen-space）
- **再** `clip(to: listViewportScreenRect)`，并在进入世界坐标前先 `translateBy(x:0, y:listViewportTopYScreen)`
- 之后保持现有世界坐标 CTM：`scale(zoomScale)` + `translate(-contentOffsetX, -contentOffset)`
- `drawingBounds` 改为 **列表视口大小**（`height=listViewportRect.height`），避免列表逻辑仍把 y=0 视为整块 view 顶部

### 3) 命中：列表坐标换算统一减去 listViewportTopYScreen

把列表相关的 `screenToWorld` 改为基于“列表局部屏幕坐标”：

- `pList = CGPoint(x: pScreen.x, y: pScreen.y - listViewportTopYScreen)`
- `worldY = contentOffset + pList.y / scale`

HUD 命中保持使用原始 screen-space 点；dropdown overlay 仍走 HUD 优先。

### 4) 吸顶阈值：改为 offset + edgePadding（消除栏目高度耦合）

分区后，列表的“上边界”已经是栏目底边；吸顶阈值应该只反映列表内部边距。

因此将 `topPinnedBaseYWorld(offset:)` 改为：

- `offset + edgePadding`（edgePadding 当前为 12，语义为列表内容内部上边距）

并同步影响：

- `computePinnedTopCandidates`
- `anchoredPinnedRect` / stack 版 `anchoredPinnedRect`
- 以及任何使用 `topPinnedBaseYWorld` 的滚动/边界逻辑

### 5) iOS/macOS 双端一致性

macOS 版本在同文件下方有一套几乎相同的 `viewportScreenSize/screenToWorld/draw`，需要做同样的分区改动，避免双端行为漂移。

## 风险点与规避

- **风险**：分区后若遗漏某些调用仍使用整块 `bounds.height`，会出现虚拟化窗口不正确、滚动边界不准、命中 y 偏移等。
- **规避**：统一用 `listViewportScreenSize/WorldSize` 替换所有使用 `viewportScreenSize/WorldSize` 的垂直维度来源；并在关键路径加一次性诊断日志（仅在数值变化时打印）验证 top/listViewportHeight 一致。

## 验证清单（手工）

- 列表内容绝不会绘制到栏目区域（严格 clip）。
- 列表滚动/缩放/水平画板平移仍正常。
- Thread/Type dropdown overlay 可覆盖到列表区域且可命中选项。
- 选中事件吸顶阈值以“栏目底边”作为屏幕上界，不再依赖硬编码栏目高度。
- iOS/macOS 行为一致。
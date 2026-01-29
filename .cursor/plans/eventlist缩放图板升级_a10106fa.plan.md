---
name: EventList缩放图板升级
overview: 将现有自绘+自维护滚动的 EventList 升级为“世界坐标系画布”：支持 10%~200% 捏合缩放（越界弹性回弹）、缩放时禁滚动、缩放后按“屏幕像素”语义滚动，并保持现有置顶/置底/锚定堆叠与严格几何命中。
todos:
  - id: design-camera
    content: 定义并接入 camera（scale + originWorldY），统一世界↔屏幕坐标换算，替换现有 contentOffset 的“屏幕单位”语义为“世界单位”。
    status: pending
  - id: ios-pinch
    content: 在 `EventListDrawView` 添加捏合缩放：手势中心锚点、10%~200%范围、越界橡皮筋与松手回弹；缩放中禁滚动与停止惯性。
    status: pending
  - id: scroll-world-math
    content: 将 iOS 触摸滚动、惯性滚动、macOS 滚轮滚动全部改为“屏幕像素滚动→世界位移除以 scale”，并同步修正 maxOffset 计算使用 viewportWorldHeight。
    status: pending
  - id: hit-test
    content: 把圆圈/行命中等全部改为先 screen→world，再用世界几何计算；保持严格几何缩放与现有 pinning 逻辑。
    status: pending
  - id: macos-magnify
    content: 在 `EventListDrawViewMac` 实现 magnify 缩放（锚点同 iOS），并在 magnify 期间禁用 scrollWheel。
    status: pending
  - id: perf
    content: 保留并扩展现有虚拟化（按世界窗口算可见范围）；必要时增加“缩放中降级绘制/缓存”开关以保证 60fps。
    status: pending
---

## 现状确认（基于现有代码）

- `EventList` 不是 SwiftUI `List/ScrollView`，而是 iOS `UIView` / macOS `NSView` 自绘 + 自己维护 `contentOffset`。
- iOS 侧 `contentOffset` 用于滚动边界与命中，将视图坐标点换算到“内容区 y”。
```456:503:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
private func rebuildDisplayModel() {
    displayItems.removeAll(keepingCapacity: true)
    displayBaseMinY.removeAll(keepingCapacity: true)
    recordIndexToDisplayIndex.removeAll(keepingCapacity: true)
    cachedTotalHeight = 0
    // ...
    var y: CGFloat = edgePadding
    for (displayIndex, item) in displayItems.enumerated() {
        displayBaseMinY.append(y)
        // ...
        y += displayItemHeight(item) + EventEntity.itemSpacing
    }
    if !displayItems.isEmpty {
        y -= EventEntity.itemSpacing // 移除末尾多余间距
    }
    cachedTotalHeight = y + edgePadding
}

private func contentRectForRecordIndex(_ recordIndex: Int, in drawingBounds: CGRect, offset: CGFloat) -> CGRect? {
    // ...
    let itemMinY = drawingBounds.minY + displayBaseMinY[displayIndex] - offset
    return CGRect(
        x: drawingBounds.minX + 12,
        y: itemMinY,
        width: drawingBounds.width - 24,
        height: EventEntity.itemHeight
    )
}
```

- iOS 侧滚动边界当前用 `calculateTotalHeight() - (customHeight ?? bounds.height)`（屏幕高度），且滚动输入直接乘 `scrollMultiplier`。
```566:579:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
var contentOffset: CGFloat = 0 {
    didSet {
        let maxOffset = max(0, calculateTotalHeight() - (customHeight ?? bounds.height))
        contentOffset = max(0, min(contentOffset, maxOffset))
        // ...
        setNeedsDisplay()
    }
}
```

- macOS 侧滚轮滚动同样是 `contentOffset -= event.deltaY * scrollMultiplier`（输入是屏幕像素语义）。
```2347:2352:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
// 更新 contentOffset（传统滚动：向上推时 deltaY 为正，contentOffset 应减少，视窗向上移动）
let oldOffset = contentOffset
contentOffset -= event.deltaY * scrollMultiplier
let newOffset = contentOffset
```


## 目标规格（你已确认/补齐）

- **缩放范围**：正常 100%；最小 10%；最大 200%；超出范围 **弹性回弹**。
- **协作**：缩放进行中 **禁止滚动**。
- **滚动语义**：缩放后滚动采用 **屏幕像素滚动**（屏幕滚动固定像素；换算到世界坐标需除以 scale）。
- **命中策略**：**严格按几何缩放**（视觉缩小=命中区域也缩小）。
- **缩放锚点**：**以手势中心为锚点**。
- **保留逻辑**：保留现有 **置顶/置底/锚定行堆叠**。
- **性能**：缩放中目标 60fps；大数据量需要分层/缓存。

## 总体设计（根因解法：引入“世界坐标 camera”统一几何/绘制/命中）

把当前“仅有垂直 contentOffset 的列表”提升为一个 camera：

- `scale`: 当前缩放（1.0=100%）。
- `originWorldY`: 视口顶部在世界坐标中的位置（可复用/替换现有 `contentOffset`）。
- 屏幕与世界的映射统一为：
  - `worldY = originWorldY + screenY / scale`
  - `screenY = (worldY - originWorldY) * scale`

这样可以同时满足：

- **缩放后显示更多行**：视口在世界坐标的高度变为 `viewportWorldHeight = viewportScreenHeight / scale`，scale 越小视口覆盖的世界高度越大。
- **屏幕像素滚动**：输入 `deltaScreenY` 转为 `deltaWorldY = deltaScreenY / scale` 再更新 `originWorldY`。
- **严格几何命中**：把触点 `screenPoint` 转成 `worldPoint`，再用世界几何做命中（圆圈半径/rect 全在世界单位里，不做最小面积补偿）。
- **保留 pinning**：将“置顶/置底”行的世界位置定义为 `originWorldY + 某个常量世界padding`，通过同一映射自然固定在屏幕边缘，同时大小随 scale 缩放。

## iOS 实施要点（`EventListDrawView`）

- **新增 camera 状态**：
  - `var zoomScale: CGFloat = 1.0`（渲染/命中/滚动共同使用）
  - `var originWorldY: CGFloat`（替代或封装现有 `contentOffset`；建议保留 `contentOffset` 作为“世界偏移”但语义改为 world units）
  - `var isPinching: Bool`（缩放进行中禁滚动）
- **捏合手势**：在 `EventListDrawView` 添加 `UIPinchGestureRecognizer`：
  - `state == .began`：记录 `startScale`、`startOriginWorldY`、手势中心点 `anchorScreen`；停止惯性 `stopDeceleration()`；设置 `isPinching = true`。
  - `state == .changed`：
    - 计算 `proposedScale = startScale * recognizer.scale`；对超界应用 rubber band（允许暂时越界）。
    - 以“手势中心为锚点”更新 origin：
      - 先算 `anchorWorldBefore = originWorldY + anchorScreenY / startScale`
      - 再令 `originWorldY = anchorWorldBefore - anchorScreenY / newScale`
    - 触发重绘（可按 displaylink 合并，避免过度 setNeedsDisplay）。
  - `state == .ended/.cancelled`：
    - 把 scale 动画回 [0.1, 2.0]（弹性回弹）。
    - `isPinching = false`。
- **滚动输入改造（屏幕像素→世界）**：
  - `ScrollResponder` 里原来 `contentOffset -= deltaY * scrollMultiplier` 改为：
    - `contentOffset -= (deltaY * scrollMultiplier) / zoomScale`
  - 惯性速度同理：当前单位是 pt/s（屏幕）；应转换到 world/s：`vWorld = vScreen / zoomScale`。
- **滚动边界/可见范围**：
  - `maxOffsetWorld = max(0, totalHeightWorld - viewportScreenHeight / zoomScale)`
  - 现有 clamp 逻辑改用 `viewportWorldHeight`。
- **绘制**：将所有布局几何尽量统一为“世界单位（=原 scale=1 的 pt）”，再通过 `zoomScale` 映射到屏幕。
  - 推荐做法：绘制前把 `CGContext` 置到 world→screen 的 CTM（包含缩放与平移），这样 `EventEntity.draw(... in: rectWorld ...)` 可以不改或少改。
  - pinned 行：将其 rectWorld 的 y 设为 `originWorldY + edgePadding + stackOffset`，这样映射后固定在屏幕顶部/底部。
- **命中**：所有 `check*Tap(at point)` 统一先做 `worldPoint = screenToWorld(point)`，再用世界几何判断。
  - 例如原先 `contentY = point.y + contentOffset`，变为 `contentYWorld = originWorldY + point.y / zoomScale`。

## macOS 实施要点（`EventListDrawViewMac`）

- **缩放手势**：实现 `override func magnify(with event: NSEvent)`：
  - 以 `event.magnification` 累加到 `zoomScale`（同样 rubber band）。
  - 锚点用 `event.locationInWindow` 转到 view 坐标作为 `anchorScreen`，并用与 iOS 相同的锚点公式更新 `originWorldY`。
  - magnify 过程中设置 `isMagnifying = true`，并在 `scrollWheel` 中直接 return（禁滚动）。
  - 结束/归零时触发回弹动画到 [0.1, 2.0]。
- **滚轮滚动**：保持“屏幕像素滚动”语义，更新为 `contentOffset -= (event.deltaY * scrollMultiplier) / zoomScale`。
- **命中/绘制/边界**：与 iOS 同一套 camera 公式。

## 弹性回弹（rubber band）建议算法

- 变更中允许暂时越界，但“越界越难再拉动”。实现为一个单调的阻尼函数（输入 rawScale 输出 rubberScale）：
  - `raw < min`：`min - f(min - raw)`
  - `raw > max`：`max + f(raw - max)`
  - `f(d)` 可用 `d * 0.2 / (1 + d * k)` 之类的阻尼（细节在实现阶段按手感微调）。
- 手势结束时，用动画把 scale 归位到 clamp(min,max)。

## 性能与缓存策略（先落地可用，再按数据量增量优化）

- **必须保留虚拟化绘制**（你现在已经在 draw 中只绘制可见项）。缩放后可见范围计算用世界窗口（`originWorldY ~ originWorldY + viewportWorldHeight`）。
- **交互期降级渲染（可选但建议预留开关）**：缩放进行中可以：
  - 跳过文本阴影/复杂装饰、或降低文本绘制频率（例如只在 `.ended` 做一次完整重绘）。
- **分层/缓存（按需）**：
  - 预计算并缓存 `displayBaseMinY`、每项高度、以及 `recordIndexToDisplayIndex`（现有已做）。
  - 若仍卡顿，再考虑对单行内容做 `CGImage` 缓存（按记录 uuid + 主题 + scale 分桶），缩放中优先复用最近桶。

## 验收清单

- scale=1.0：视觉与当前 `EventList` 一致。
- scale 从 1.0 捏合到 0.1：行高/矩形/圆圈/间距同步缩小；同屏可见行数明显增加（允许部分行）。
- 超过 0.1 或 2.0：继续拉动有阻尼，松手回弹到边界。
- 缩放中不滚动；缩放结束后滚动“屏幕像素手感”一致。
- 命中严格几何：缩小后圆圈更难点（符合你选择）。
- iOS/macOS 均能稳定 60fps（至少在典型数据量；大数据量按缓存策略迭代）。
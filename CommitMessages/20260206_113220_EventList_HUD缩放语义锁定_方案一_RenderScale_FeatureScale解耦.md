20260206_113220

## 需求回放
在 HUD 顶部栏增加一个锁定按钮（用锁符号文字 `🔒/🔓`）。

锁定开启后：
- pinch/magnify **仍然缩放当前 list 的画面**（像缩放图片一样）
- 但不触发原来的“语义缩放逻辑”：
  - 圆圈装饰的 shrink/fade（`decorVisibility` 相关）
  - 卡片背景/边框随缩放染色（`tintProgress` 相关）
  - 泳道绘制与缩进（laneMode 相关：画泳道、卡片缩进、lane panel 露出等）

---

## 方案一：RenderScale / FeatureScale 解耦（根因级）
### 核心思想
把现有的 `zoomScale` 拆成两种“口径”：
- **RenderScale（渲染缩放）**：继续使用现有 `zoomScale`，由 pinch/magnify 改变；用于世界→屏幕变换、命中测试坐标换算、滚动边界等。这样画面就能像图片一样被缩放。
- **FeatureScale（语义缩放）**：新增 `featureZoomScale`，锁定时固定为 `1.0`；所有“缩小<100% 才出现”的语义效果（圆圈 fade、卡片 tint、泳道/缩进）统一改用它。

---

## 修改点 1：HUD 增加 🔒/🔓 按钮，并上抛 toggle action

### 修改前（HUD 无锁按钮）
```swift
// Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
// struct EventListCanvasHud.Model / enum Hit / enum Action (修改前：无锁按钮)
struct Model {
    var zoomScale: CGFloat
    var threads: [Thread]
    var selectedThreadUUID: String?
    var selectedRecordType: Record.RecordType?
    var isLoading: Bool
}

enum Hit: Equatable {
    case refresh
    case reset
    case threadToggle
    case typeToggle
    // ...
}

enum Action: Equatable {
    case refresh
    case reset
    case toggleThreadDropdown
    case toggleTypeDropdown
    // ...
}
```

### 修改后（新增 isZoomLocked + 🔒/🔓 控件 + Action.toggleZoomLock）
```swift
// Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
// struct EventListCanvasHud.Model / enum Hit / enum Action (修改后：加入锁按钮)
struct Model {
    var zoomScale: CGFloat
    // 语义锁定开关：仅用于 HUD 显示与点击；真正的缩放语义由宿主控制
    var isZoomLocked: Bool
    var threads: [Thread]
    var selectedThreadUUID: String?
    var selectedRecordType: Record.RecordType?
    var isLoading: Bool
}

enum Hit: Equatable {
    case refresh
    case reset
    case zoomLockToggle   // 🔒/🔓 点击命中
    case threadToggle
    case typeToggle
    // ...
}

enum Action: Equatable {
    case refresh
    case reset
    case toggleZoomLock   // 上抛给宿主切换锁定状态
    case toggleThreadDropdown
    case toggleTypeDropdown
    // ...
}
```

### HUD 布局与绘制（percent 左侧插入 lock 按钮）
```swift
// Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
// computeLayout(...) / drawControls(...) (修改后关键逻辑)
let zoomLockTitle = (model.isZoomLocked ? "🔒" : "🔓") as NSString
let zoomLockW = zoomLockTitle.size(withAttributes: btnAttrs).width + 10 * 2
let zoomLockRect = CGRect(x: refreshRect.minX - 8 - zoomLockW, y: controlY, width: zoomLockW, height: controlH)

// percent 放在 lock 的左侧（保持右侧按钮组：% | 🔒 | 刷新 | 复位）
let percentRect = CGRect(
    x: zoomLockRect.minX - 8 - percentSize.width,
    y: contentBaseH / 2 - percentSize.height / 2,
    width: percentSize.width,
    height: percentSize.height
)

drawButton(layout.zoomLockRectLocal, pressed: state.pressedHit == .zoomLockToggle, title: model.isZoomLocked ? "🔒" : "🔓")
```

> 说明：HUD 内部只负责绘制/命中并上抛 `Action.toggleZoomLock`；真正的锁定状态与语义缩放由宿主（`EventListDrawView`）维护。

---

## 修改点 2：EventList 宿主引入 isZoomLocked + featureZoomScale（语义缩放冻结为 100%）

### 修改前：缩放 = 一个 zoomScale（既影响渲染，也触发语义效果）
```swift
// Thread_Ver_0/EventMap/EventList.swift
// class EventListDrawView (修改前：无锁定/无 featureZoomScale)
fileprivate private(set) var zoomScale: CGFloat = 1.0

// HUD 只接收 zoomScale
zoomScale: zoomScale

// 语义效果直接用 zoomScale
let decorV = eventListDecorVisibility(zoomScale: zoomScale)
let indentPerLevel = indentWorldPerLevel()      // 内部使用 zoomScale
if zoomScale < 0.999, indentPerLevel > 0.0001 { // laneMode gate
    // draw lanes...
}
```

### 修改后：RenderScale=zoomScale；FeatureScale=featureZoomScale（锁定时=1）
```swift
// Thread_Ver_0/EventMap/EventList.swift
// class EventListDrawView / EventListDrawViewMac (修改后：双口径缩放)
fileprivate private(set) var zoomScale: CGFloat = 1.0          // RenderScale：pinch 仍然改变它
fileprivate private(set) var isZoomLocked: Bool = false        // 🔒/🔓 状态
private var featureZoomScale: CGFloat { isZoomLocked ? 1.0 : zoomScale } // FeatureScale：锁定时语义冻结为 100%

// HUD 额外接收 isZoomLocked 用于显示 🔒/🔓
zoomScale: zoomScale,
isZoomLocked: isZoomLocked
```

### HUD action 接线：toggle -> setZoomLocked()
```swift
// Thread_Ver_0/EventMap/EventList.swift
// func handleCanvasHudAction(...) / func setZoomLocked(...)
case .toggleZoomLock:
    setZoomLocked(!isZoomLocked, source: "hud")

private func setZoomLocked(_ locked: Bool, source: String) {
    guard locked != isZoomLocked else { return }
    isZoomLocked = locked

    // 锁定切换会改变语义口径（泳道/缩进/gap/可见度），因此需要重新 clamp 与重绘
    if !isZoomLocked {
        // 解锁：若当前已缩小进入 laneMode，则对齐到 laneModeMinOffsetX（方向2语义）
        let minX = laneModeMinOffsetX()
        if minX < -0.0001 { contentOffsetX = minX }
    }
    clampOffsetsToBounds()
    pinnedTopRecordUUIDs = computePinnedTopCandidates()
    pinnedBottomRecordUUIDs = computePinnedBottomCandidates()

    onCameraChanged?(camera)
    setNeedsDisplay()
}
```

---

## 修改点 3：将“语义缩放效果”统一改用 featureZoomScale

### 3.1 圆圈 shrink/fade + 卡片 tint：decorVisibility 改用 featureZoomScale
```swift
// Thread_Ver_0/EventMap/EventList.swift
// override func draw(_:) (iOS/macOS 同步修改)
// 修改前：let decorV = eventListDecorVisibility(zoomScale: zoomScale)
// 修改后：锁定时 featureZoomScale=1 => decorV 恒为 1（不 shrink/fade；tintProgress=0）
let decorV = eventListDecorVisibility(zoomScale: featureZoomScale)
```

### 3.2 圆圈点击命中：可见度 gate 改用 featureZoomScale
```swift
// Thread_Ver_0/EventMap/EventList.swift
// func checkCircleTap/checkRedCircleTap/checkEditCircleTap/checkBlueCircleTap (iOS/macOS)
// 修改前：zoomScale 变小 => decorVisibility 变小 => 命中直接 return nil（圆圈不可交互）
// 修改后：锁定时 featureZoomScale=1 => 圆圈始终可交互（仅随整体画面缩放）
if eventListDecorVisibility(zoomScale: featureZoomScale) <= eventListDecorVisibilityEpsilon { return nil }
```

### 3.3 泳道/缩进：indentWorldPerLevel 与 laneToCardGapWorld 改用 featureZoomScale
```swift
// Thread_Ver_0/EventMap/EventList.swift
// func indentWorldPerLevel() / func laneToCardGapWorld()
// 修改前：使用 zoomScale（缩小必触发缩进与 gap）
// 修改后：使用 featureZoomScale（锁定时=1 => 缩进/gap 都为 0，不进入 laneMode）
let s = max(featureZoomScale, 0.0001)
if s >= 0.999 { return 0 }
```

### 3.4 泳道绘制开关：laneMode gate 改用 featureZoomScale
```swift
// Thread_Ver_0/EventMap/EventList.swift
// override func draw(_:) lane block (iOS/macOS)
let indentPerLevel = indentWorldPerLevel()
// 修改前：if zoomScale < 0.999, indentPerLevel > 0.0001
// 修改后：锁定时 featureZoomScale=1 => 不绘制泳道
if featureZoomScale < 0.999, indentPerLevel > 0.0001 {
    // draw lanes...
}
```

---

## 最终效果（与需求对应）
- **锁定开启**：pinch/magnify 仍然改变 `zoomScale`（画面缩放、HUD 百分比变化），但圆圈不再 shrink/fade、卡片不再染色、泳道与缩进不再出现。
- **锁定关闭**：恢复原有“缩小触发语义效果”的行为。


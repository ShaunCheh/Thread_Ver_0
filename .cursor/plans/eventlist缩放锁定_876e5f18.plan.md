---
name: EventList缩放锁定
overview: 在 HUD 增加锁定按钮（🔒/🔓）。锁定开启后仍允许 pinch/magnify 改变画面缩放，但将所有“语义缩放效果”（圆圈 shrink/fade、卡片 tint、泳道/缩进出现、laneMode 相机强制左对齐等）统一冻结为 100% 语义，从根因上解耦“渲染缩放”和“语义缩放”。
todos:
  - id: hud-lock-button
    content: 在 `EventListCanvasHud` 中新增锁按钮（🔒/🔓），完善 layout/hit/action/draw，并将 Action 上抛到宿主。
    status: pending
  - id: eventlist-lock-state
    content: 在 `EventListDrawView` 与 `EventListDrawViewMac` 增加 `isZoomLocked` 与 `featureZoomScale`，HUD action 触发切换。
    status: pending
  - id: feature-scale-plumbing
    content: 将圆圈 decorVisibility、卡片 tint、泳道/缩进/laneMode 相关判断统一改用 `featureZoomScale`，确保锁定时完全回到 100% 语义。
    status: pending
  - id: lint-check
    content: 对修改过的 Swift 文件跑一次 lints/诊断，修复因新增字段/enum case 导致的编译级问题（如 switch 未穷尽）。
    status: pending
---

## 设计要点（方案一：双尺度 RenderScale / FeatureScale）

- **RenderScale（渲染缩放）**：继续使用现有 `zoomScale`，由 pinch/magnify 改变，并用于 `CanvasWorldTransform(camera.scale: ...)`、`screenToWorld()`、`viewportWorldSize()`、滚动边界与命中测试。
- **FeatureScale（语义缩放口径）**：新增 `featureZoomScale = isZoomLocked ? 1.0 : zoomScale`。
- 任何“缩放<100% 才触发”的逻辑统一改为使用 `featureZoomScale`。
- 锁定时 `featureZoomScale==1`，因此：不触发圆圈 shrink/fade、不触发 card tint、不进入 laneMode（不画泳道/不缩进/不走 laneModeMinOffsetX 左对齐）。

## 需要修改的文件与关键落点

- [Thread_Ver_0/EventMap/EventList.swift](Thread_Ver_0/EventMap/EventList.swift)
- **状态**：在 `EventListDrawView`（iOS）与 `EventListDrawViewMac`（macOS）内新增 `isZoomLocked: Bool` 与计算属性 `featureZoomScale`。
- **语义缩放入口替换**：
- `eventListDecorVisibility(zoomScale: ...)` 的调用从 `zoomScale` 改为 `featureZoomScale`（iOS/macOS 各一处：列表绘制处 `decorV`，以及各类圆圈命中测试的 early-return 判断）。
- `indentWorldPerLevel()` / `laneToCardGapWorld()` 的内部从使用 `zoomScale` 改为使用 `featureZoomScale`（锁定时缩进与 gap 为 0）。
- 泳道绘制开关：从 `if zoomScale < 0.999, indentPerLevel > ...` 改为 `if featureZoomScale < 0.999, indentPerLevel > ...`（并确保 `indentPerLevel` 由 `featureZoomScale` 推导）。
- `laneModeMinOffsetX()` / laneMode 诊断里对 `zoomScale<0.999` 的判断改用 `featureZoomScale`（防止锁定时误进入 laneMode 分支）。
- **HUD 接线**：`makeCanvasHud(model: ...)` 额外传入 `isZoomLocked`；`handleCanvasHudAction` 增加 `.toggleZoomLock` 分支切换 `isZoomLocked` 并触发重绘。

- [Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift](Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift)
- **Model**：新增 `isZoomLocked: Bool`。
- **交互**：为锁按钮新增 `Hit.lockToggle` 与 `Action.toggleZoomLock`。
- **布局**：在右侧 `%` 文本附近新增 `lockRectLocal/lockRect`（建议放在 `%` 左侧，按钮文字为 `model.isZoomLocked ? "🔒" : "🔓"`）。同时把 `rightGroupLeft` 从 `percentRect.minX` 调整为 `lockRect.minX`，保证 Thread/Type 宽度计算正确。
- **绘制**：`drawControls` 复用现有 `drawButton` 绘制锁按钮。
- **命中**：`computeHit` 增加对 `lockRect.contains(p)` 的判断。

## 验证点（实现后）

- **锁定关闭**：行为与当前一致（缩小触发圆圈 fade、card tint、泳道/缩进出现）。
- **锁定开启**：
- pinch/magnify 仍改变画面缩放与 `%` 显示；
- 圆圈不再随缩小 shrink/fade（`decorVisibility==1`），卡片背景不染色（`tintProgress==0`），泳道与缩进不出现（`indentWorldPerLevel()==0`，lane drawing 分支不进入），laneMode 的 X 左对齐不再触发。
- iOS/macOS 行为一致。

## 约定/默认

- `isZoomLocked` 默认 `false`，暂不做持久化；如需持久化可再加 `@AppStorage` 或外部绑定。
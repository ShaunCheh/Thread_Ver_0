20260203_165318_EventListCanvasHud_顶栏按钮下半截被裁剪_坐标系local_screen分离_方案B修复

## 问题现象
- 顶栏（Thread/Type/刷新/复位/缩放百分比）按钮 **下半部分没有显示出来**，像是被裁剪掉。

## 根因定位（坐标系混用导致“二次平移 + 被 clip 裁剪”）

### 修改前：`Layout` 的控件 rect 全部是 screen 坐标，但 draw 阶段又做了一次 `translateBy(contentOriginScreen)`
这会造成控件在 y 方向被平移两次，最终在 `clip(to: barFrame)` 裁剪下，**底部被切掉**。

```113:146:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
// draw(ctx:frame:rt:)
// 1) 先 clip 到 barFrame
ctx.cg.saveGState()
ctx.cg.clip(to: frame)

// 2) 再 translate 到 contentOriginScreen（并扣除 scrollX）
let scrollX = max(0, min(st.contentScrollX, layout.maxScrollX))
ctx.cg.translateBy(x: layout.contentOriginScreen.x - scrollX, y: layout.contentOriginScreen.y)

// 3) 然后 drawControls 仍然用 layout.xxxRect（当时 layout.xxxRect 已经是 screen 坐标）
drawControls(ctx: ctx, layout: layout, state: st)
ctx.cg.restoreGState()
```

而在布局计算中，控件 rect 通过 `map(...)` 已经映射到 screen：

```423:446:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
// computeLayout(env:barFrame:state:)
// map to screen coords (content origin - scrollX)
func map(_ r: CGRect) -> CGRect {
    CGRect(
        x: l.contentOriginScreen.x + r.minX - scrollX,
        y: l.contentOriginScreen.y + r.minY,
        width: r.width,
        height: r.height
    )
}
l.refreshRect = map(refreshRect)
l.resetRect   = map(resetRect)
l.threadRect  = map(threadRect)
l.typeRect    = map(typeRect)
l.percentRect = map(percentRect)
```

结论：**rect 已经是 screen 坐标，draw 又 translate 一次 → 二次平移 → clip 裁掉下半截。**

## 修复方案（方案B）：local/screen 坐标分离，语义明确

### 修改后：`Layout` 同时保存 localRect（用于 draw）与 screenRect（用于 hitTest/overlay）

```79:105:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
struct Layout {
    // ...
    // controls (local coords, used for draw after translate)
    var threadRectLocal: CGRect = .zero
    var typeRectLocal: CGRect = .zero
    var refreshRectLocal: CGRect = .zero
    var resetRectLocal: CGRect = .zero
    var percentRectLocal: CGRect = .zero

    // controls (screen coords, used for hitTest + dropdown anchor)
    var threadRect: CGRect = .zero
    var typeRect: CGRect = .zero
    var refreshRect: CGRect = .zero
    var resetRect: CGRect = .zero
    var percentRect: CGRect = .zero
    // ...
}
```

### 修改后：`computeLayout` 填充两套 rect

```434:446:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
// local rects (draw)
l.resetRectLocal = resetRect
l.refreshRectLocal = refreshRect
l.percentRectLocal = percentRect
l.threadRectLocal = threadRect
l.typeRectLocal = typeRect

// screen rects (hit/overlay)
l.resetRect = map(resetRect)
l.refreshRect = map(refreshRect)
l.percentRect = map(percentRect)
l.threadRect = map(threadRect)
l.typeRect = map(typeRect)
```

### 修改后：`drawControls` 使用 localRect 绘制；命中与下拉仍使用 screenRect

```498:549:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
// drawControls(ctx:layout:state:)
drawButton(layout.refreshRectLocal, pressed: state.pressedHit == .refresh, title: model.isLoading ? "加载中…" : "刷新", enabled: !model.isLoading)
drawButton(layout.resetRectLocal, pressed: state.pressedHit == .reset, title: "复位")
drawButton(layout.threadRectLocal, pressed: state.pressedHit == .threadToggle || state.dropdown == .thread, title: threadTitle())
drawButton(layout.typeRectLocal, pressed: state.pressedHit == .typeToggle || state.dropdown == .type, title: typeTitle())

percentText.draw(in: layout.percentRectLocal, withAttributes: attrs)
```

## 结果
- 顶栏按钮不再出现“下半截被裁剪”的问题。
- CanvasUI HUD 的坐标语义清晰：**draw 用 local**（配合 translate/clip），**hitTest/overlay 用 screen**（无二次平移风险）。\n


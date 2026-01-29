# 20260129_110010_EventList_ZoomableCanvas_ZoomBinding_PersistHUD

本文记录两次连续修改的**落地结果**：
- `EventList` 升级为“可缩放图板”（世界坐标系缩放，10%~200%，越界弹性回弹；缩放时禁止滚动；滚动采用屏幕像素语义；命中严格几何缩放）。
- 在 SwiftUI 层补齐“产品能力”：缩放比例 `Binding`、持久化（`@AppStorage`）、右上角 HUD 显示百分比 + 一键复位。

> 说明：代码片段均来自本次工作区 `git diff` 的真实内容，分为“修改前/修改后”对照。  
> 代码块第一行使用注释标注文件路径与关键函数/类型名。

---

## 1) SwiftUI 层：`EventList` 暴露 `zoomScale` Binding（可被持久化/复位）

### 修改前

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventList (SwiftUI View)
// Before: 不暴露缩放状态，外部无法持久化/显示/复位
struct EventList: View {
    let records: [Record]
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    let scrollMultiplier: CGFloat

    init(records: [Record], width: CGFloat? = nil, height: CGFloat? = nil, showBorder: Bool = true, scrollMultiplier: CGFloat = 1.0) {
        self.records = records
        self.width = width
        self.height = height
        self.showBorder = showBorder
        self.scrollMultiplier = scrollMultiplier
    }
}
```

### 修改后

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventList (SwiftUI View)
// After: 增加 zoomScale Binding，允许外部 @AppStorage 持久化、HUD 展示与一键复位
struct EventList: View {
    let records: [Record]
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    let scrollMultiplier: CGFloat
    @Binding var zoomScale: CGFloat

    /// zoomScale 默认 1.0，允许外部不关心缩放时保持旧用法不改
    init(
        records: [Record],
        width: CGFloat? = nil,
        height: CGFloat? = nil,
        showBorder: Bool = true,
        scrollMultiplier: CGFloat = 1.0,
        zoomScale: Binding<CGFloat> = .constant(1.0)
    ) {
        self.records = records
        self.width = width
        self.height = height
        self.showBorder = showBorder
        self.scrollMultiplier = scrollMultiplier
        self._zoomScale = zoomScale
    }
}
```

---

## 2) iOS：原生视图缩放变化回写 SwiftUI + SwiftUI 外部复位/恢复下发到原生视图

### 修改前

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListViewiOS (UIViewRepresentable)
// Before: 原生缩放状态无法回传/同步到 SwiftUI；SwiftUI 也无法控制原生缩放
struct EventListViewiOS: UIViewRepresentable {
    let records: [Record]
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    let scrollMultiplier: CGFloat
    @Binding var previewImageItem: ImagePreviewItem?
    @Binding var editingRecord: Record?
}
```

### 修改后

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListViewiOS (UIViewRepresentable)
// Function: makeCoordinator / makeUIView / updateUIView
// After:
// - 新增 zoomScale Binding
// - 通过 onZoomScaleChanged 将原生 pinch 缩放回写 SwiftUI
// - 通过 setZoomScaleFromExternal 将 SwiftUI 的复位/持久化恢复下发到原生视图（并用 Coordinator 防回环）
struct EventListViewiOS: UIViewRepresentable {
    let records: [Record]
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    let scrollMultiplier: CGFloat
    @Binding var zoomScale: CGFloat
    @Binding var previewImageItem: ImagePreviewItem?
    @Binding var editingRecord: Record?

    final class Coordinator {
        var zoomScale: Binding<CGFloat>
        var isApplyingFromSwiftUI: Bool = false

        init(zoomScale: Binding<CGFloat>) {
            self.zoomScale = zoomScale
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(zoomScale: $zoomScale)
    }

    func makeUIView(context: Context) -> EventListDrawView {
        let view = EventListDrawView()
        // ... 省略 records/size 等配置 ...
        view.onZoomScaleChanged = { newScale in
            // 回写到 SwiftUI（避免 updateUIView 设置时形成回环）
            guard !context.coordinator.isApplyingFromSwiftUI else { return }
            DispatchQueue.main.async {
                context.coordinator.zoomScale.wrappedValue = newScale
            }
        }
        return view
    }

    func updateUIView(_ uiView: EventListDrawView, context: Context) {
        // ... 省略 records/size 等配置 ...

        // SwiftUI -> 原生视图：外部复位/持久化恢复时应用缩放
        if abs(uiView.zoomScale - zoomScale) > 0.0005 {
            context.coordinator.isApplyingFromSwiftUI = true
            uiView.setZoomScaleFromExternal(zoomScale, animated: true)
            context.coordinator.isApplyingFromSwiftUI = false
        }

        uiView.setNeedsDisplay()
    }
}
```

---

## 3) iOS：`EventListDrawView` 暴露“外部设置缩放”入口，并在缩放变化时回调

### 修改前

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListDrawView (UIView)
// Before: 没有 onZoomScaleChanged 回调，也没有外部设置缩放的 API
class EventListDrawView: UIView {
    var onImageCircleTap: (([String], Int) -> Void)?
    var onEditCircleTap: ((Record) -> Void)?
}
```

### 修改后

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListDrawView (UIView)
// Function: setZoomScaleKeepingAnchor / setZoomScaleFromExternal
// After:
// - onZoomScaleChanged：缩放变更回调给 SwiftUI
// - setZoomScaleFromExternal：外部（HUD复位/持久化恢复）触发的缩放设置
class EventListDrawView: UIView, UIGestureRecognizerDelegate {
    var onImageCircleTap: (([String], Int) -> Void)?
    var onEditCircleTap: ((Record) -> Void)?
    var onZoomScaleChanged: ((CGFloat) -> Void)?

    private func setZoomScaleKeepingAnchor(_ newScale: CGFloat, anchorScreen: CGPoint, anchorWorld: CGPoint) {
        zoomScale = max(0.0001, newScale)
        // ... 省略 offset 计算、clamp ...
        onZoomScaleChanged?(zoomScale)
        setNeedsDisplay()
    }

    /// 外部设置缩放（例如 SwiftUI 复位/持久化恢复）
    func setZoomScaleFromExternal(_ scale: CGFloat, animated: Bool) {
        let target = max(minZoomScale, min(maxZoomScale, scale))
        let anchor = CGPoint(x: bounds.midX, y: bounds.midY)
        let anchorWorld = screenToWorld(anchor)
        stopDeceleration()
        stopZoomAnimation()
        if animated {
            // 复用已有的回弹/动画机制
            zoomAnimStartTime = CACurrentMediaTime()
            zoomAnimFromScale = zoomScale
            zoomAnimToScale = target
            zoomAnimAnchorScreen = anchor
            zoomAnimAnchorWorld = anchorWorld
            let link = CADisplayLink(target: self, selector: #selector(stepZoomBounce(_:)))
            link.add(to: .main, forMode: .common)
            zoomDisplayLink = link
        } else {
            setZoomScaleKeepingAnchor(target, anchorScreen: anchor, anchorWorld: anchorWorld)
        }
    }
}
```

---

## 4) macOS：缩放变化回写 SwiftUI + SwiftUI 外部复位/恢复下发到原生视图

### 修改前

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListViewMacOS (NSViewRepresentable)
// Before: 无 zoomScale Binding；无法在 SwiftUI 层做 HUD/持久化/复位
struct EventListViewMacOS: NSViewRepresentable {
    let records: [Record]
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    let scrollMultiplier: CGFloat
}
```

### 修改后

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListViewMacOS (NSViewRepresentable)
// Function: makeCoordinator / makeNSView / updateNSView
// After: 与 iOS 同样的双向同步策略（Coordinator 防回环）
struct EventListViewMacOS: NSViewRepresentable {
    let records: [Record]
    let width: CGFloat?
    let height: CGFloat?
    let showBorder: Bool
    let scrollMultiplier: CGFloat
    @Binding var zoomScale: CGFloat

    final class Coordinator {
        var zoomScale: Binding<CGFloat>
        var isApplyingFromSwiftUI: Bool = false

        init(zoomScale: Binding<CGFloat>) {
            self.zoomScale = zoomScale
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(zoomScale: $zoomScale)
    }

    func makeNSView(context: Context) -> EventListDrawViewMac {
        let view = EventListDrawViewMac()
        // ... 省略 records/size 等配置 ...
        view.onZoomScaleChanged = { newScale in
            guard !context.coordinator.isApplyingFromSwiftUI else { return }
            DispatchQueue.main.async {
                context.coordinator.zoomScale.wrappedValue = newScale
            }
        }
        return view
    }

    func updateNSView(_ nsView: EventListDrawViewMac, context: Context) {
        // ... 省略 records/size 等配置 ...
        if abs(nsView.zoomScale - zoomScale) > 0.0005 {
            context.coordinator.isApplyingFromSwiftUI = true
            nsView.setZoomScaleFromExternal(zoomScale, animated: true)
            context.coordinator.isApplyingFromSwiftUI = false
        }
        nsView.needsDisplay = true
    }
}
```

对应原生视图增加外部设置 API 与回调：

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListDrawViewMac (NSView)
// Function: setZoomScaleKeepingAnchor / setZoomScaleFromExternal
class EventListDrawViewMac: NSView {
    fileprivate private(set) var zoomScale: CGFloat = 1.0
    var onZoomScaleChanged: ((CGFloat) -> Void)? = nil

    private func setZoomScaleKeepingAnchor(_ newScale: CGFloat, anchorScreen: CGPoint, anchorWorld: CGPoint) {
        zoomScale = max(0.0001, newScale)
        // ... 省略 offset 计算、clamp ...
        onZoomScaleChanged?(zoomScale)
        needsDisplay = true
    }

    func setZoomScaleFromExternal(_ scale: CGFloat, animated: Bool) {
        // 复用已有回弹/动画（Timer 60fps）
        // ... 省略 ...
    }
}
```

---

## 5) `RecordList`：缩放持久化 + HUD 百分比显示 + 一键复位

### 修改前

```swift
// File: Thread_Ver_0/RecordList.swift
// Type: RecordList (SwiftUI View)
// Before: 直接展示 EventList；没有缩放状态管理/持久化/HUD
struct RecordList: View {
    @ObservedObject var config = Config.shared

    var body: some View {
        // ...
        #if os(iOS)
        EventList(records: filteredRecords, height: availableHeight, scrollMultiplier: 1.0)
        #elseif os(macOS)
        EventList(records: filteredRecords, scrollMultiplier: 10.0)
        #endif
    }
}
```

### 修改后

```swift
// File: Thread_Ver_0/RecordList.swift
// Type: RecordList (SwiftUI View)
// Function: eventListZoomScaleBinding / body(GeometryReader)
// After:
// - @AppStorage 持久化缩放
// - ZStack 右上角 HUD：显示百分比 + “复位(100%)”
// - 将 zoomScale Binding 传给 EventList，实现 SwiftUI 与原生缩放同步
struct RecordList: View {
    @ObservedObject var config = Config.shared

    /// EventList 缩放持久化（10%~200% 由底层回弹约束）
    @AppStorage("eventlist_zoom_scale") private var storedEventListZoomScale: Double = 1.0

    private var eventListZoomScaleBinding: Binding<CGFloat> {
        Binding<CGFloat>(
            get: { CGFloat(storedEventListZoomScale) },
            set: { storedEventListZoomScale = Double($0) }
        )
    }

    var body: some View {
        // ...
        ZStack(alignment: .topTrailing) {
            #if os(iOS)
            EventList(
                records: filteredRecords,
                height: availableHeight,
                scrollMultiplier: 1.0,
                zoomScale: eventListZoomScaleBinding
            )
            #elseif os(macOS)
            EventList(
                records: filteredRecords,
                height: availableHeight,
                scrollMultiplier: 10.0,
                zoomScale: eventListZoomScaleBinding
            )
            #endif

            HStack(spacing: 10) {
                Text(\"\\(Int((storedEventListZoomScale * 100).rounded()))%\")\n+                    .font(.caption)\n+                    .monospacedDigit()\n+                    .foregroundColor(.secondary)\n+\n+                Button(\"复位\") {\n+                    storedEventListZoomScale = 1.0\n+                }\n+                .font(.caption)\n+                .buttonStyle(.bordered)\n+                .controlSize(.small)\n+            }\n+            .padding(.trailing, 12)\n+            .padding(.top, 8)\n+        }
    }
}
```

---

## 6) 结论：这次补齐解决了什么
- **缩放状态可观测**：原生 pinch/magnify 变更能回写到 SwiftUI（HUD 百分比会随手势变化）。
- **缩放状态可控**：SwiftUI 层可触发“复位到 100%”，并下发到原生视图生效（带动画）。
- **缩放状态可持久化**：App 重启后 `@AppStorage("eventlist_zoom_scale")` 会恢复上次比例（再下发到原生视图）。


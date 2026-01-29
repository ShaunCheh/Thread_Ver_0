# 20260129_120359_EventList_Camera_SingleSourceOfTruth_FixPinchStall

本次修改将 `EventList` 的缩放状态从“仅 scale（`zoomScale`）”升级为“**Camera（scale + offsetX/Y）**”的**单一真源**，并在 SwiftUI ↔ 原生视图同步时引入“交互中不下发”的规则，以解决 **pinch 缩放过程中画面突然停住/抖动** 的根因：**双写入方竞争（SwiftUI update 与原生手势同时写状态，且锚点不同）**。

> 说明：代码片段为本次真实改动的“修改前/修改后”对照节选。  
> 每个代码块第一行都用注释标明文件路径与关键类型/函数名，并补充必要功能注释。  
> 不包含 gif diff。

---

## 1) 新增 `EventListCamera`：把 scale + offset 统一成可持久化的相机状态

### 修改前（无 Camera，只有 scale Binding）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventList
// Before: SwiftUI 侧只持有 zoomScale；offset 完全在原生内部，不可控/不可持久化
struct EventList: View {
    let scrollMultiplier: CGFloat
    @Binding var zoomScale: CGFloat
}
```

### 修改后（Camera 单一真源）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListCamera
// After: 单一真源：scale + offset（世界坐标）一起作为“相机状态”对外暴露
struct EventListCamera: Equatable {
    var scale: CGFloat
    var offset: CGPoint

    static let `default` = EventListCamera(scale: 1.0, offset: .zero)
}
```

---

## 2) SwiftUI API：`EventList` 从 `zoomScale` Binding 升级为 `camera` Binding

### 修改前

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventList
// Before: 只暴露 zoomScale，SwiftUI 无法感知/控制 offset
struct EventList: View {
    @Binding var zoomScale: CGFloat

    init(..., zoomScale: Binding<CGFloat> = .constant(1.0)) {
        self._zoomScale = zoomScale
    }
}
```

### 修改后

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventList
// After: 只暴露 camera；scale/offset 统一由 camera 驱动（避免双写入方）
struct EventList: View {
    @Binding var camera: EventListCamera

    init(..., camera: Binding<EventListCamera> = .constant(.default)) {
        self._camera = camera
    }
}
```

---

## 3) iOS：Representable 由“回写 scale / 外部设置 scale”升级为“回写 Camera / 外部设置 Camera”

### 修改前

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListViewiOS
// Function: updateUIView(_:context:)
// Before: SwiftUI updateUIView 会根据 zoomScale 差值反复下发 setZoomScaleFromExternal(animated: true)
//         与 pinch 手势写入同时发生时，会因锚点不同造成竞争
struct EventListViewiOS: UIViewRepresentable {
    @Binding var zoomScale: CGFloat

    func updateUIView(_ uiView: EventListDrawView, context: Context) {
        if abs(uiView.zoomScale - zoomScale) > 0.0005 {
            uiView.setZoomScaleFromExternal(zoomScale, animated: true)
        }
    }
}
```

### 修改后（根治点：单真源 + 交互中不下发）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListViewiOS
// Function: makeUIView(context:) / updateUIView(_:context:)
// After:
// - Native -> SwiftUI：onCameraChanged 回写 camera（scale+offset）
// - SwiftUI -> Native：仅在非 pinch 交互中下发 camera（animated: false）
struct EventListViewiOS: UIViewRepresentable {
    @Binding var camera: EventListCamera

    func makeUIView(context: Context) -> EventListDrawView {
        let view = EventListDrawView()
        view.onCameraChanged = { newCamera in
            // 回写到 SwiftUI（Coordinator 防回环）
        }
        return view
    }

    func updateUIView(_ uiView: EventListDrawView, context: Context) {
        // 交互中不下发，避免与 pinch 抢写导致“缩放突然停住/抖动”
        if !uiView.isPinching && uiView.camera != camera {
            uiView.setCameraFromExternal(camera, animated: false)
        }
    }
}
```

---

## 4) iOS 原生视图：对外暴露 `camera`，并在相机变化时统一回调

### 修改前

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListDrawView
// Before: 只有 onZoomScaleChanged / setZoomScaleFromExternal，offset 隐藏且由不同锚点重算
class EventListDrawView: UIView {
    var onZoomScaleChanged: ((CGFloat) -> Void)?
    func setZoomScaleFromExternal(_ scale: CGFloat, animated: Bool) { ... }
}
```

### 修改后（关键：offset 也纳入“可控状态”）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListDrawView
// Function: camera(get/set) / setCameraFromExternal(_:animated:) / setZoomScaleKeepingAnchor(...)
// After:
// - camera = (scale + offsetX/Y) 的统一表达
// - pinch 更新时只更新 camera，并回调 onCameraChanged
// - 外部设置 camera 时直接应用 offset，避免外部“用中心锚点重算 offset”抢写
class EventListDrawView: UIView {
    var onCameraChanged: ((EventListCamera) -> Void)?

    var camera: EventListCamera {
        get { EventListCamera(scale: zoomScale, offset: CGPoint(x: contentOffsetX, y: contentOffset)) }
        set { applyCamera(newValue) }
    }

    private func setZoomScaleKeepingAnchor(_ newScale: CGFloat, anchorScreen: CGPoint, anchorWorld: CGPoint) {
        // pinch 的锚点数学只在这里发生，结果以 camera 形式对外公开
        // ...
        onCameraChanged?(camera)
    }

    func setCameraFromExternal(_ camera: EventListCamera, animated: Bool) {
        // 非动画路径：直接应用 scale + offset（并 clamp）
        // 动画路径：仅对 scale 做动画，offset 不再由中心锚点重算
    }
}
```

---

## 5) macOS：同样升级为 Camera，并在 magnify 交互中禁止下发外部状态

### 修改前

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListViewMacOS
// Before: @Binding zoomScale；updateNSView 会在 magnify 过程中下发 setZoomScaleFromExternal
struct EventListViewMacOS: NSViewRepresentable {
    @Binding var zoomScale: CGFloat
}
```

### 修改后

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Type: EventListViewMacOS
// Function: updateNSView(_:context:)
// After: 交互中不下发（isMagnifying），只同步 camera
struct EventListViewMacOS: NSViewRepresentable {
    @Binding var camera: EventListCamera

    func updateNSView(_ nsView: EventListDrawViewMac, context: Context) {
        if !nsView.isMagnifying && nsView.camera != camera {
            nsView.setCameraFromExternal(camera, animated: false)
        }
    }
}
```

---

## 6) `RecordList`：持久化从 `eventlist_zoom_scale` 升级为 Camera（三键），并做一次性迁移

### 修改前

```swift
// File: Thread_Ver_0/RecordList.swift
// Type: RecordList
// Before: 只持久化 zoomScale；offset 不持久化，也无法复位到“完整视口”
@AppStorage("eventlist_zoom_scale") private var storedEventListZoomScale: Double = 1.0
```

### 修改后

```swift
// File: Thread_Ver_0/RecordList.swift
// Type: RecordList
// Function: eventListCameraBinding / onAppear(迁移)
// After:
// - 持久化 camera：scale + offsetX + offsetY
// - 一次性迁移 legacy zoomScale -> camera.scale（offset 置 0）
@AppStorage("eventlist_camera_scale") private var storedCameraScale: Double = 1.0
@AppStorage("eventlist_camera_offset_x") private var storedCameraOffsetX: Double = 0.0
@AppStorage("eventlist_camera_offset_y") private var storedCameraOffsetY: Double = 0.0
@AppStorage("eventlist_zoom_scale") private var legacyZoomScale: Double = 1.0
@AppStorage("eventlist_camera_migrated") private var cameraMigrated: Bool = false

private var eventListCameraBinding: Binding<EventListCamera> { ... }

.onAppear {
    if !cameraMigrated {
        storedCameraScale = legacyZoomScale
        storedCameraOffsetX = 0.0
        storedCameraOffsetY = 0.0
        cameraMigrated = true
    }
}
```

---

## 结论（对应日志问题的“根治点”）
- 以前：SwiftUI update 与 pinch 同时写（且锚点不同）→ 竞争 → 缩放中途“停住/抖动”
- 现在：**Camera 单一真源 + 交互中不下发** → 不再抢写 → pinch/magnify 连续稳定


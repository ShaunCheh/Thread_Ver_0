20260209_121914_EventList_Thread高亮_置灰_方案C

## 目标

在 `EventList` 顶部 HUD（栏目）中，在 **Thread 筛选按钮后面**新增一个 **Thread 高亮按钮（下拉选择 Thread）**。

- **选择某个 Thread 后**：未命中的 Record 行整体变浅（置灰/变淡），包括：
  - 卡片背景/边框
  - detail 文字
  - type 标签（背景 + 文字）
  - 右侧圆圈装饰（绿/红/橙/蓝圈及蓝圈数字）
- **命中规则**：`(record.threadRefs ?? []).contains(highlightThreadUUID)`（你指定的 contains 语义）
- **方案C**：采用“两遍绘制”保证高亮行视觉层级：先画未命中 dim，再画命中 normal。
- **状态持久化**：使用系统 `@AppStorage("eventlist_highlight_thread_uuid")`，重启仍保留。

## 修改前 vs 修改后（行为）

- **修改前**：
  - HUD 仅支持筛选：`Thread` 下拉 + `Type` 下拉；无“高亮 Thread”概念。
  - 列表渲染没有针对 thread 的“置灰/高亮层级”渲染策略。
- **修改后**：
  - HUD 新增 `高亮: ...` 下拉按钮（位于 `Thread:` 与 `Type:` 之间）。
  - 选择高亮 thread 后：
    - 未命中行整体变浅（dimAlpha=0.28）。
    - 命中行保持正常，且由于两遍绘制，命中行始终在 dim 层之上。
  - **关键根因修复**：圆圈装饰内部会 `setAlpha(decorVisibility)`，会覆盖外层置灰 alpha；本次将其改为 `decorVisibility * extraAlpha`，保证圆圈也随整行一起变浅。

## 关键实现点（根因/机制）

- **为什么需要额外处理圆圈装饰**：
  - 行整体置灰通常通过 `context.setAlpha(dimAlpha)` 实现。
  - 但装饰绘制内部原本会再次 `setAlpha(decorVisibility)`，导致外层 alpha 被覆盖（表现为“卡片淡了，但圆圈不淡”）。
  - 因此需要把装饰内部 alpha 改为乘法：`alpha = decorVisibility * extraAlpha`。

- **两遍绘制（方案C）**：
  - 当 `highlightThreadUUID != nil` 时：
    - pass0：画未命中 record，`alpha = dimAlpha`
    - pass1：画命中 record，`alpha = 1.0`
  - DateHeader（日期行）只画一次，不参与置灰（保持信息密度与可读性）。

## 代码变更（按文件，diff 摘要）

### 1) `Thread_Ver_0/RecordList.swift`

- **新增**：`@AppStorage("eventlist_highlight_thread_uuid")` 持久化高亮 Thread UUID（空字符串代表 nil）。
- **新增**：`highlightThreadUUIDBinding`（String? <-> String）。
- **变更**：`EventList(...)` 传入 `highlightThreadUUID`。
- **变更**：`loadThreads()` 完成后校验高亮 UUID 是否仍存在，不存在则回退为关闭。

```diff
# File: Thread_Ver_0/RecordList.swift | Struct: RecordList | Func: highlightThreadUUIDBinding / loadThreads()
diff --git a/Thread_Ver_0/RecordList.swift b/Thread_Ver_0/RecordList.swift
index c326e2c..64ee7d3 100644
--- a/Thread_Ver_0/RecordList.swift
+++ b/Thread_Ver_0/RecordList.swift
@@ -18,6 +18,9 @@ struct RecordList: View {
     @AppStorage("eventlist_camera_offset_y") private var storedCameraOffsetY: Double = 0.0
     @AppStorage("eventlist_zoom_scale") private var legacyZoomScale: Double = 1.0
     @AppStorage("eventlist_camera_migrated") private var cameraMigrated: Bool = false
+
+    /// Thread 高亮（持久化）：空字符串表示 nil（不启用高亮）
+    @AppStorage("eventlist_highlight_thread_uuid") private var storedHighlightThreadUUID: String = ""
     
     @State private var records: [Record] = []
     @State private var threads: [Thread] = []
@@ -72,6 +75,13 @@ struct RecordList: View {
             }
         )
     }
+
+    private var highlightThreadUUIDBinding: Binding<String?> {
+        Binding<String?>(
+            get: { storedHighlightThreadUUID.isEmpty ? nil : storedHighlightThreadUUID },
+            set: { storedHighlightThreadUUID = $0 ?? "" }
+        )
+    }
     
     var body: some View {
@@ -134,6 +144,7 @@ struct RecordList: View {
                             camera: eventListCameraBinding,
                             selectedThreadUUID: $selectedThreadUUID,
                             selectedRecordType: $selectedRecordType,
+                            highlightThreadUUID: highlightThreadUUIDBinding,
                             isLoading: isLoading,
                             onRefreshRequested: {
                                 loadRecords()
@@ -148,6 +159,7 @@ struct RecordList: View {
                             camera: eventListCameraBinding,
                             selectedThreadUUID: $selectedThreadUUID,
                             selectedRecordType: $selectedRecordType,
+                            highlightThreadUUID: highlightThreadUUIDBinding,
                             isLoading: isLoading,
                             onRefreshRequested: {
                                 loadRecords()
@@ -194,10 +206,16 @@ struct RecordList: View {
                        !loadedThreads.contains(where: { $0.uuid == selected }) {
                         self.selectedThreadUUID = nil
                     }
+                    // 若当前高亮的 thread 已不存在，则回退到 nil（不启用高亮）
+                    if !self.storedHighlightThreadUUID.isEmpty,
+                       !loadedThreads.contains(where: { $0.uuid == self.storedHighlightThreadUUID }) {
+                        self.storedHighlightThreadUUID = ""
+                    }
                 case .failure(let error):
                     Debugger.error("🧵 RecordList: 加载 Thread 失败: \(error.localizedDescription)")
                     self.threads = []
                     self.selectedThreadUUID = nil
+                    self.storedHighlightThreadUUID = ""
                 }
             }
         }
```

### 2) `Thread_Ver_0/EventMap/EventList.swift`

- **新增 API**：`EventList` / `EventListViewiOS` / `EventListViewMacOS` 增加 `@Binding highlightThreadUUID`。
- **桥接回写**：增加 `onHighlightChanged` 回调与 `isApplyingHighlightFromSwiftUI` gate，避免 SwiftUI<->原生视图回环。
- **HUD 接线**：`makeCanvasHud(model:)` 传入 `highlightThreadUUID`；`handleCanvasHudAction` 新增 `.selectHighlightThread` 分支（只改高亮，不触发筛选回调）。
- **渲染接线**：world draw 调用 `drawVisibleItems/drawPinnedOverlays` 传入 `highlightThreadUUID` 与 `dimAlpha=0.28`。
- **布局**：为了容纳新增按钮，HUD 内部内容基准宽度从 `520` 调整为 `680`。

```diff
# File: Thread_Ver_0/EventMap/EventList.swift | Struct: EventList / EventListViewiOS / EventListViewMacOS | Class: EventListDrawView / EventListDrawViewMac
diff --git a/Thread_Ver_0/EventMap/EventList.swift b/Thread_Ver_0/EventMap/EventList.swift
index 0c93dae..634df99 100644
--- a/Thread_Ver_0/EventMap/EventList.swift
+++ b/Thread_Ver_0/EventMap/EventList.swift
@@ -74,6 +74,9 @@ struct EventList: View {
     @Binding var selectedThreadUUID: String?
     @Binding var selectedRecordType: Record.RecordType?
+
+    /// Thread 高亮（不影响筛选，仅影响渲染置灰），由外部持有单一真源（@AppStorage 持久化）
+    @Binding var highlightThreadUUID: String?
@@ -102,6 +105,7 @@ struct EventList: View {
         selectedThreadUUID: Binding<String?> = .constant(nil),
         selectedRecordType: Binding<Record.RecordType?> = .constant(nil),
+        highlightThreadUUID: Binding<String?> = .constant(nil),
         isLoading: Bool = false,
@@ -130,6 +135,7 @@ struct EventList: View {
             selectedThreadUUID: $selectedThreadUUID,
             selectedRecordType: $selectedRecordType,
+            highlightThreadUUID: $highlightThreadUUID,
@@ -204,6 +211,7 @@ struct EventListViewiOS: UIViewRepresentable {
     @Binding var selectedThreadUUID: String?
     @Binding var selectedRecordType: Record.RecordType?
+    @Binding var highlightThreadUUID: String?
@@ -275,6 +293,14 @@ struct EventListViewiOS: UIViewRepresentable {
+        view.highlightThreadUUID = highlightThreadUUID
+        view.onHighlightChanged = { newUUID in
+            guard !context.coordinator.isApplyingHighlightFromSwiftUI else { return }
+            DispatchQueue.main.async {
+                context.coordinator.highlightThreadUUID.wrappedValue = newUUID
+            }
+        }
@@ -319,6 +345,13 @@ struct EventListViewiOS: UIViewRepresentable {
+        if !uiView.isHudDropdownOpen && uiView.highlightThreadUUID != highlightThreadUUID {
+            context.coordinator.isApplyingHighlightFromSwiftUI = true
+            uiView.highlightThreadUUID = highlightThreadUUID
+            context.coordinator.isApplyingHighlightFromSwiftUI = false
+        }
@@ -1162,7 +1195,7 @@ class EventListDrawView: UIView, UIGestureRecognizerDelegate {
-    private let hudBarSize: CGSize = CGSize(width: 520, height: 40)
+    private let hudBarSize: CGSize = CGSize(width: 680, height: 40)
@@ -1192,6 +1225,7 @@ class EventListDrawView: UIView, UIGestureRecognizerDelegate {
                 threads: threads,
                 selectedThreadUUID: selectedThreadUUID,
+                highlightThreadUUID: highlightThreadUUID,
                 selectedRecordType: selectedRecordType,
@@ -1209,11 +1243,14 @@ class EventListDrawView: UIView, UIGestureRecognizerDelegate {
-        case .toggleThreadDropdown, .toggleTypeDropdown, .closeDropdown, .threadPageUp, .threadPageDown:
+        case .toggleThreadDropdown, .toggleHighlightThreadDropdown, .toggleTypeDropdown, .closeDropdown, .threadPageUp, .threadPageDown:
             break
@@ -1292,8 +1329,22 @@ class EventListDrawView: UIView, UIGestureRecognizerDelegate {
+    var highlightThreadUUID: String? = nil {
+        didSet {
+            // ... 日志 + setNeedsDisplay()
+        }
+    }
+    var onHighlightChanged: ((String?) -> Void)? = nil
@@ -3405,6 +3456,8 @@ class EventListDrawView: UIView, UIGestureRecognizerDelegate {
+            highlightThreadUUID: highlightThreadUUID,
+            dimAlpha: 0.28,
@@ -3428,6 +3481,8 @@ class EventListDrawView: UIView, UIGestureRecognizerDelegate {
+            highlightThreadUUID: highlightThreadUUID,
+            dimAlpha: 0.28,
@@ -3563,6 +3618,7 @@ struct EventListViewMacOS: NSViewRepresentable {
+    @Binding var highlightThreadUUID: String?
@@ -3683,7 +3763,7 @@ class EventListDrawViewMac: NSView {
-    private let hudBarSize: CGSize = CGSize(width: 520, height: 40)
+    private let hudBarSize: CGSize = CGSize(width: 680, height: 40)
@@ -3793,7 +3877,10 @@ class EventListDrawViewMac: NSView {
+    var highlightThreadUUID: String? = nil { didSet { needsDisplay = true } }
+    var onHighlightChanged: ((String?) -> Void)? = nil
@@ -6035,6 +6122,8 @@ class EventListDrawViewMac: NSView {
+            highlightThreadUUID: highlightThreadUUID,
+            dimAlpha: 0.28,
@@ -6058,6 +6147,8 @@ class EventListDrawViewMac: NSView {
+            highlightThreadUUID: highlightThreadUUID,
+            dimAlpha: 0.28,
```

> 注：上面是“关键 hunks 摘要”，完整变更以 `git diff Thread_Ver_0/EventMap/EventList.swift` 为准。

### 3) `Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift`

- **新增**：`Model.highlightThreadUUID`
- **新增**：`Dropdown.highlightThread` + 对应 Hit/Action（toggle + select）
- **新增**：布局中插入 `highlightThreadRect`（位于 thread/type 之间）
- **新增**：按钮绘制 `高亮: ...` 与下拉列表（复用 thread 列表 + 分页）

```diff
# File: Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift | Struct: EventListCanvasHud | Func: computeLayout / drawControls / drawDropdownOverlay
diff --git a/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift b/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
index 6c40d34..e3eae16 100644
--- a/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
+++ b/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasHud.swift
@@ -27,6 +27,8 @@ struct EventListCanvasHud: CanvasUIElement {
         var isZoomLocked: Bool
         var threads: [Thread]
         var selectedThreadUUID: String?
+        /// Thread 高亮（不影响筛选，仅用于渲染置灰）。nil 表示不启用高亮
+        var highlightThreadUUID: String?
@@ -34,7 +36,7 @@ struct EventListCanvasHud: CanvasUIElement {
-    enum Dropdown: Equatable { case none, thread, type }
+    enum Dropdown: Equatable { case none, thread, highlightThread, type }
@@ -42,11 +44,13 @@ struct EventListCanvasHud: CanvasUIElement {
         case zoomLockToggle
         case threadToggle
+        case highlightThreadToggle
@@
         case threadSelect(String?)            // nil = 全部
+        case highlightThreadSelect(String?)   // nil = 全部（不启用高亮）
@@ -57,11 +61,13 @@ struct EventListCanvasHud: CanvasUIElement {
         case toggleZoomLock
         case toggleThreadDropdown
+        case toggleHighlightThreadDropdown
@@
         case selectThread(String?)
+        case selectHighlightThread(String?)
@@ -88,6 +94,7 @@ struct EventListCanvasHud: CanvasUIElement {
         var threadRectLocal: CGRect = .zero
+        var highlightThreadRectLocal: CGRect = .zero
@@ -96,6 +103,7 @@ struct EventListCanvasHud: CanvasUIElement {
         var threadRect: CGRect = .zero
+        var highlightThreadRect: CGRect = .zero
@@ -195,6 +203,7 @@ struct EventListCanvasHud: CanvasUIElement {
                 if layout.zoomLockRect.contains(p) { return .zoomLockToggle }
                 if layout.threadRect.contains(p) { return .threadToggle }
+                if layout.highlightThreadRect.contains(p) { return .highlightThreadToggle }
@@ -298,6 +309,8 @@ struct EventListCanvasHud: CanvasUIElement {
                     case .toggleThreadDropdown:
                         st.dropdown = (st.dropdown == .thread) ? .none : .thread
+                    case .toggleHighlightThreadDropdown:
+                        st.dropdown = (st.dropdown == .highlightThread) ? .none : .highlightThread
@@ -432,11 +446,19 @@ struct EventListCanvasHud: CanvasUIElement {
-        let threadW = min(220, max(140, leftMaxW * 0.62))
-        let typeW = min(140, max(90, leftMaxW - threadW - 10))
+        // 右侧 group 不变；左侧增加一个“高亮”控件（Thread / Highlight / Type）
+        let typeW = min(140, max(90, leftMaxW * 0.18))
+        // ... remaining/threadW/highlightW ...
@@ -560,6 +607,7 @@ struct EventListCanvasHud: CanvasUIElement {
         drawButton(layout.threadRectLocal, pressed: state.pressedHit == .threadToggle || state.dropdown == .thread, title: threadTitle())
+        drawButton(layout.highlightThreadRectLocal, pressed: state.pressedHit == .highlightThreadToggle || state.dropdown == .highlightThread, title: highlightThreadTitle())
         drawButton(layout.typeRectLocal, pressed: state.pressedHit == .typeToggle || state.dropdown == .type, title: typeTitle())
```

### 4) `Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift`

- **根因修复（装饰 alpha）**：`fillScaledCircle(...)` 增加 `extraAlpha`，内部 alpha 改为 `visibility * extraAlpha`；蓝圈数字绘制同理。
- **方案C 两遍绘制**：
  - `drawVisibleItems(...)` 新增参数 `highlightThreadUUID` / `dimAlpha`；
  - DateHeader 单独绘制一次；
  - Record 两遍绘制：先 dim，再 normal。
- **Pinned/Anchored 同步**：`drawPinnedOverlays(...)` 同样支持高亮与两遍绘制。

```diff
# File: Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift | Func: drawVisibleItems / drawPinnedOverlays / drawRecordDecor / fillScaledCircle
diff --git a/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift b/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
index b852532..f7c6fcd 100644
--- a/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
+++ b/Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
@@ -52 +52,2 @@ enum EventListCanvasWorldList {
-        visibility: CGFloat
+        visibility: CGFloat,
+        extraAlpha: CGFloat
@@ -54 +55,2 @@ enum EventListCanvasWorldList {
-        withCenteredScaleAndAlpha(context: context, center: center, scale: visibility, alpha: visibility) {
+        let a = max(0, min(1, extraAlpha))
+        withCenteredScaleAndAlpha(context: context, center: center, scale: visibility, alpha: visibility * a) {
@@ -77,0 +80,2 @@ enum EventListCanvasWorldList {
+        highlightThreadUUID: String? = nil,
+        dimAlpha: CGFloat = 0.28,
@@ -81,0 +86,23 @@ enum EventListCanvasWorldList {
+        func isHighlighted(_ record: Record) -> Bool {
+            guard let h = highlightThreadUUID else { return true }
+            return (record.threadRefs ?? []).contains(h)
+        }
+        // ... drawOne(...) + activeHighlight ...
@@ -325,0 +359,2 @@ enum EventListCanvasWorldList {
+        highlightThreadUUID: String? = nil,
+        dimAlpha: CGFloat = 0.28,
@@ -390,0 +434,36 @@ enum EventListCanvasWorldList {
+        // Records: 方案C 两遍绘制（先 dim，再 normal），确保命中行位于置灰层之上
+        let passes: [Bool] = activeHighlight ? [true, false] : [false]
+        for drawDimmed in passes {
+            for displayIndex in visibleRange {
+                // hit=contains(highlightThreadUUID)
+                // a = dimAlpha / 1.0
+                // drawRecord(...)
+            }
+        }
@@ -419 +491,2 @@ enum EventListCanvasWorldList {
-        decorVisibility: CGFloat
+        decorVisibility: CGFloat,
+        extraAlpha: CGFloat
@@ -465 +539 @@ enum EventListCanvasWorldList {
-                withCenteredScaleAndAlpha(context: context, center: blueCenter, scale: decorVisibility, alpha: decorVisibility) {
+                withCenteredScaleAndAlpha(context: context, center: blueCenter, scale: decorVisibility, alpha: decorVisibility * a) {
```

## 备注

- 本次改动**不创建/修改数据文件**，仅新增 UI 状态与渲染逻辑。
- `dimAlpha` 当前固定为 `0.28`（在 `EventList.swift` 调用 worldlist 时传入），后续可按视觉效果调整。

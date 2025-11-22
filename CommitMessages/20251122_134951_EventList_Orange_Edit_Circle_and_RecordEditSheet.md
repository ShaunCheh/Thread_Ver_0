# EventList: Orange Edit Circle + RecordEditSheet integration

- Timestamp: 2025-11-22 13:49:51
- Scope: `Thread_Ver_0/EventMap/EventList.swift`, `Thread_Ver_0/RecordEditSheet.swift`, `Thread_Ver_0/Record.swift`

## Summary
- 在每条记录右侧现有圆圈（绿/红/蓝）左边新增一个“橙色圆圈”（编辑）。
- 点击橙色圆圈后，弹出系统 Sheet 容器的编辑组件 `RecordEditSheet`，用于编辑该条记录的基础信息（演示版）。
- 为支持 `.sheet(item:)`，`Record` 增加 `Identifiable`（`id = uuid`）。
- 修正 `EventList` 新增参数与 `.sheet` 的缩进，统一链式调用风格（功能不变）。

## Key Changes

### 1) SwiftUI 侧：新增编辑状态与 Sheet 弹出
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: body (iOS branch)
// Purpose: Maintain an editing state and present a system sheet for record editing.
@State private var previewImageItem: ImagePreviewItem? = nil
@State private var editingRecord: Record? = nil

EventListViewiOS(
    records: records,
    width: width,
    height: height,
    showBorder: showBorder,
    scrollMultiplier: scrollMultiplier,
    previewImageItem: $previewImageItem,
    editingRecord: $editingRecord
)
.sheet(item: $editingRecord) { record in
    RecordEditSheet(record: record) {
        Debugger.log("🧵 编辑完成，记录 uuid=\(record.uuid)")
    }
}
```

### 2) UIViewRepresentable 侧：桥接编辑回调
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Struct: EventListViewiOS
// Func: makeUIView(_:)/updateUIView(_:)
// Purpose: Bridge onEditCircleTap from draw view to SwiftUI state.
@Binding var previewImageItem: ImagePreviewItem?
@Binding var editingRecord: Record?

view.onEditCircleTap = { record in
    Debugger.log("🟠 EventList: onEditCircleTap fired for uuid=\(record.uuid)")
    DispatchQueue.main.async { self.editingRecord = record }
}
```

### 3) 绘制与命中：新增橙色圆圈（编辑）
```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Func: draw(_:) 片段（每条记录右侧圆圈绘制顺序：绿 → 红 → 橙 → 蓝(附件)）
// Purpose: Orange circle placed left to the red circle; opens edit sheet on tap.
// 橙色圆圈（编辑）
let orangeCenterX = redCenterX - (2 * circleRadius + spacing)
let orangeCircleRect = CGRect(
    x: orangeCenterX - circleRadius,
    y: circleCenterY - circleRadius,
    width: circleRadius * 2,
    height: circleRadius * 2
)
context.setFillColor(UIColor.orange.cgColor)
context.fillEllipse(in: orangeCircleRect)
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Func: touchesBegan(_:with:) 命中检测（优先检测蓝→橙→红→绿）
// Purpose: Trigger onEditCircleTap when orange circle is tapped.
// 优先检测橙色圆圈（编辑记录）
if let editIndex = checkEditCircleTap(at: touchLocation) {
    Debugger.log("🟠 [橙圈点击] 行: #\(editIndex)")
    if editIndex >= 0, editIndex < records.count {
        let record = records[editIndex]
        DispatchQueue.main.async { [weak self] in
            self?.onEditCircleTap?(record)
        }
    }
    class EditTapResponder: TouchResponder {
        func handleMove(touch: UITouch, in view: UIView) {}
        func handleEnd(touch: UITouch) {}
    }
    touchResponders[touch] = EditTapResponder()
    continue
}
```

### 4) 编辑组件：RecordEditSheet（系统 Sheet 容器）
```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Struct: RecordEditSheet
// Purpose: System sheet to edit basic fields (demo). Persist if needed in onDone.
struct RecordEditSheet: View {
    let record: Record
    let onDone: () -> Void
    ...
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("基本信息")) { ... }
                Section(header: Text("Thread 关联（只读预览）")) { ... }
                Section(header: Text("附件（只读预览）")) { ... }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { onDone(); dismiss() }
                }
            }
        }
    }
}
```

### 5) Record 支持 `.sheet(item:)`
```swift
// File: Thread_Ver_0/Record.swift
// Purpose: Support Identifiable for sheet(item:).
struct Record: Codable, Identifiable {
    ...
    var id: String { uuid }
}
```

## Notes
- 缩进：统一 `EventListViewiOS(...)` 参数与链式 `.sheet` 缩进；不影响功能，仅样式修正。
- 编辑表单当前为演示版，未直接写回文件；如需持久化，可在 `onDone` 回调触发保存逻辑。*** End Patch


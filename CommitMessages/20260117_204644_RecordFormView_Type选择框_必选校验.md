20260117_204644_RecordFormView_Type选择框_必选校验

## 变更目标

- **把 cue/move 从按钮切换改为下拉选择框（Menu）**：交互风格与 Thread 选择一致
- **默认不选 type**：初始为“未选择类型”
- **type 未选择不允许提交**：
  - UI 层禁用 Confirm
  - 逻辑层 `handleConfirm()` 强校验（双保险）

## 影响范围

- **仅修改**：`Thread_Ver_0/RecordFormView.swift`

## 关键实现点

- **类型状态改为可选**：`@State private var selectedType: Record.RecordType? = nil`
- **UI 布局调整**：
  - `headerSection` 中移除原先 cue/move 双按钮
  - 将 type 的 `Menu` 放入 `threadPickerSection`（紧跟 Thread 选择器后面）
- **提交约束**：
  - `confirmButton`：`.disabled(selectedType == nil)` 并对背景色做灰化提示
  - `handleConfirm()`：使用 `guard let selectedTypeValue = selectedType else { ... }`，并**避免变量遮蔽**导致 “selectedType 是 let 常量” 的编译错误

## 关键代码摘录

```swift
// Thread_Ver_0/RecordFormView.swift
// struct RecordFormView: View
// 功能：type 改为可选；默认 nil 表示未选择，未选择时不允许提交。
/// nil 表示“未选择类型”，未选择时不允许提交
@State private var selectedType: Record.RecordType? = nil
```

```swift
// Thread_Ver_0/RecordFormView.swift
// private var threadPickerSection: some View
// 功能：在 Thread 的 Menu 下方增加“类型”Menu（cue/move），并用 checkmark 显示当前选择。
Text("类型")
    .font(.headline)
Menu {
    Button("未选择类型") {
        selectedType = nil
        Debugger.log("🏷️ TypePicker: 清除选择")
    }
    Button {
        selectedType = .cue
        Debugger.log("🏷️ TypePicker: 选中 cue")
    } label: {
        HStack {
            Text("cue")
            if selectedType == .cue {
                Spacer()
                Image(systemName: "checkmark")
            }
        }
    }
    Button {
        selectedType = .move
        Debugger.log("🏷️ TypePicker: 选中 move")
    } label: {
        HStack {
            Text("move")
            if selectedType == .move {
                Spacer()
                Image(systemName: "checkmark")
            }
        }
    }
} label: { typePickerLabel }
```

```swift
// Thread_Ver_0/RecordFormView.swift
// private var confirmButton: some View
// 功能：type 未选择时禁用 Confirm，并将按钮背景灰化提示。
Button(action: {
    #if os(iOS)
    isDetailFocused = false
    #endif
    handleConfirm()
}) {
    Label("Confirm", systemImage: "checkmark.circle.fill")
        .background(selectedType == nil ? Color.gray.opacity(0.5) : Color.accentColor)
}
.disabled(selectedType == nil)
```

```swift
// Thread_Ver_0/RecordFormView.swift
// private func handleConfirm()
// 功能：提交时强校验 type 必选；并避免使用同名变量遮蔽 @State selectedType（否则后续清空表单会出现 “selectedType is a 'let' constant”）。
guard let selectedTypeValue = selectedType else {
    alertTitle = "输入错误"
    alertMessage = "请选择记录类型（cue / move）"
    showingAlert = true
    return
}

let record = Record(
    type: selectedTypeValue,
    detail: trimmedDetail,
    customDate: selectedDate,
    attachments: imageAttachments.isEmpty ? nil : imageAttachments,
    threadRefs: selectedThreadRefs
)
```


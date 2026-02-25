# 20260225_215530_RecordEditSheet_iOS时间可编辑_自定义秒级弹窗替代UIDatePicker

> 时间戳来自系统命令：`date +"%Y%m%d_%H%M%S"`  
> 本文记录：在 iOS 的 `RecordEditSheet`（橙色圆圈点击后的编辑 Sheet）中，实现**时间可编辑**，并由于系统 `UIDatePicker` 不支持“秒”选择，新增一个**自定义秒级弹窗**替代系统时间弹窗；保存后同步写回 `Record.time`，保持既有 `yyyyMMdd_HHmmss` 格式化方式。

---

## 1. 修改前 vs 修改后

### 1.1 修改前（问题）

- iOS 编辑 Sheet (`RecordEditSheet`) 里，“时间”仅展示 `record.time` 文本，不可编辑。
- 即使改成系统 `DatePicker`，底层 `UIDatePicker` 也只支持到“分钟”（`hourAndMinute`），**无法选择秒**。

### 1.2 修改后（结果）

- iOS 编辑 Sheet 中：
  - 可以修改**日期**与**时间**；
  - 时间选择提供 **时/分/秒**（若系统为 12 小时制则额外提供 AM/PM 转盘）；
  - 点击“完成”保存后，将 `Record.time` 写回为 `yyyyMMdd_HHmmss`（包含秒），与“记录表单”一致（`en_US_POSIX`）。
- macOS 维持原来的系统 `DatePicker(.compact, .hourAndMinute)`（仍仅到分钟），未做秒级弹窗替换。

---

## 2. iOS：编辑页时间改为可编辑（入口与保存）

文件：`Thread_Ver_0/RecordEditSheet.swift`

### 2.1 修改前：仅展示 `record.time`

```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: body（修改前示意）
HStack {
    Text("时间")
    Spacer()
    Text(record.time)
        .font(.footnote)
        .foregroundColor(.secondary)
}
```

### 2.2 修改后：点击“选择”弹出自定义秒级弹窗

```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: body（iOS 分支，修改后）
@State private var selectedDate: Date
@State private var isSecondsTimePickerPresented: Bool = false

HStack {
    Text("时间")
    Spacer()
    Button {
        selectedDate = Date()
    } label: {
        HStack(spacing: 6) {
            Image(systemName: "clock.arrow.circlepath")
            Text("复位")
        }
    }
    .buttonStyle(.bordered)
}

Button {
    isSecondsTimePickerPresented = true
} label: {
    HStack {
        Text("选择")
        Spacer()
        Text(formatDateToRecordTime(selectedDate))
            .font(.footnote)
            .foregroundColor(.secondary)
        Image(systemName: "chevron.right")
            .font(.footnote)
            .foregroundColor(.secondary)
    }
}
.buttonStyle(.plain)
.sheet(isPresented: $isSecondsTimePickerPresented) {
    SecondsDateTimePickerSheet(selection: $selectedDate)
}
```

### 2.3 保存写回：用相同格式化方式写回 `Record.time`

```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: persistEdits()
let updated = Record(
    uuid: record.uuid,
    time: formatDateToRecordTime(selectedDate), // ✅ 写回 yyyyMMdd_HHmmss（含秒）
    type: selectedType,
    detail: detailText,
    preceding: record.preceding,
    attachments: attachments.isEmpty ? nil : attachments,
    threadRefs: record.threadRefs
)
```

### 2.4 时间 parse/format：保持与“记录表单”一致（`en_US_POSIX` + `yyyyMMdd_HHmmss`）

```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: formatDateToRecordTime(_:)
private func formatDateToRecordTime(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyyMMdd_HHmmss"
    return formatter.string(from: date)
}

// File: Thread_Ver_0/RecordEditSheet.swift
// Func: parseRecordTime(_:)
private static func parseRecordTime(_ time: String) -> Date? {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyyMMdd_HHmmss"
    return formatter.date(from: time)
}
```

---

## 3. iOS：新增自定义秒级弹窗（替代系统 UIDatePicker 时间弹窗）

新增文件：`Thread_Ver_0/SecondsDateTimePickerSheet.swift`（仅 iOS 编译）

### 3.1 组件形态

- 上半部分：日期选择（系统 `DatePicker`，只选日期）
- 下半部分：转盘（`Picker(.wheel)`）
  - 24 小时制：时（0-23）/分（0-59）/秒（0-59）
  - 12 小时制：时（1-12）/分（0-59）/秒（0-59）+ AM/PM

```swift
// File: Thread_Ver_0/SecondsDateTimePickerSheet.swift
// Type: SecondsDateTimePickerSheet
struct SecondsDateTimePickerSheet: View {
    @Binding var selection: Date

    @State private var datePart: Date
    @State private var hour: Int
    @State private var minute: Int
    @State private var second: Int
    @State private var ampm: Int

    private let usesAMPM: Bool
    // ...
}
```

### 3.2 “完成”提交：合成年月日 + 时分秒（以及 AM/PM -> 24小时）并写回绑定

```swift
// File: Thread_Ver_0/SecondsDateTimePickerSheet.swift
// Func: commit()
private func commit() {
    let cal = Calendar.current

    let hour24: Int = {
        if !usesAMPM { return hour }
        let h = hour % 12
        return ampm == 1 ? (h + 12) : h
    }()

    var comps = cal.dateComponents([.year, .month, .day], from: datePart)
    comps.hour = hour24
    comps.minute = minute
    comps.second = second

    if let d = cal.date(from: comps) {
        selection = d
    }
}
```

---

## 4. 为什么必须自定义（根因）

- SwiftUI 的 `DatePicker` 在 iOS 上底层由 `UIDatePicker` 承载。
- `UIDatePicker` 的“时间选择”能力在系统 UI 上仅到“分钟”，并不提供“秒”这一列，因此无法通过配置直接开启秒选择。
- 因此若业务要求“秒”，需要自定义一个秒级选择 UI（本次用转盘弹窗实现）。


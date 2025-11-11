# Record Time Manual Override & Reset Behavior

- Timestamp: 2025-11-11 17:54:16
- Purpose: Allow user-set time to persist across tab switches and view appearances unless explicitly reset; add a reset button to restore auto-refresh behavior.
- Scope: `Thread_Ver_0/RecordFormView.swift`

## Summary
- Introduced `userAdjustedTime` state: marks that the user manually changed the time (DatePicker interaction).
- Introduced `isProgrammaticDateChange` guard: prevents programmatic assignments to `selectedDate` from being misinterpreted as manual changes.
- Conditional auto-refresh logic: On `onAppear` and when the Record tab becomes active (via `refreshTrigger`), the time is only refreshed to `Date()` if the user has NOT manually adjusted it.
- Changed the former "当前" button to a "复位" (reset) button that sets the current time and clears the manual override flag, re-enabling future automatic refreshes.
- After successful save, the form resets time programmatically and clears the manual flag to prepare for fresh entries.

## Key Changes

### 1) State additions and logic for manual override
```swift
// File: Thread_Ver_0/RecordFormView.swift
// Struct: RecordFormView
// Feature: Track manual time adjustments and prevent unwanted refreshes.

@State private var userAdjustedTime: Bool = false      // 用户是否手动调整过时间
@State private var isProgrammaticDateChange: Bool = false // 程序性修改防止误判
```

### 2) DatePicker change handling
```swift
// File: Thread_Ver_0/RecordFormView.swift
// Location: DatePicker + onChange handler
// Functionality: Mark manual adjustment only when not programmatic.

DatePicker(
    "",
    selection: $selectedDate,
    displayedComponents: [.date, .hourAndMinute]
)
.datePickerStyle(.compact)
.labelsHidden()
.frame(maxWidth: .infinity, alignment: .leading)
.onChange(of: selectedDate) { _ in
    if !isProgrammaticDateChange {
        userAdjustedTime = true
        Debugger.log("🖐️ 用户通过DatePicker调整了时间")
    }
}
```

### 3) Conditional auto-refresh on appear and tab switch
```swift
// File: Thread_Ver_0/RecordFormView.swift
// Hooks: onAppear & .onChange(of: refreshTrigger)
// Behavior: Refresh only if user hasn't manually set time.

.onAppear {
    if !userAdjustedTime {
        isProgrammaticDateChange = true
        selectedDate = Date()
        Debugger.log("⏱️ 进入记录页，自动刷新为当前时间（未手动调整过）")
        DispatchQueue.main.async { isProgrammaticDateChange = false }
    } else {
        Debugger.log("⏱️ 进入记录页，检测到用户手动时间，保持不变")
    }
}
.onChange(of: refreshTrigger) { _ in
    if !userAdjustedTime {
        isProgrammaticDateChange = true
        selectedDate = Date()
        Debugger.log("🔁 切换到记录Tab，自动刷新为当前时间（未手动调整过）")
        DispatchQueue.main.async { isProgrammaticDateChange = false }
    } else {
        Debugger.log("🔁 切换到记录Tab，检测到用户手动时间，保持不变")
    }
}
```

### 4) Reset button (formerly "当前")
```swift
// File: Thread_Ver_0/RecordFormView.swift
// UI Element: Reset button inside time section
// Purpose: Restore current time AND allow future automatic refreshes.

Button(action: {
    // 复位：设置为当前时间，并清除“手动调整”状态
    isProgrammaticDateChange = true
    selectedDate = Date()
    DispatchQueue.main.async { isProgrammaticDateChange = false }
    userAdjustedTime = false
    Debugger.log("⏰ 复位时间为当前，并清除手动调整标记")
}) {
    HStack(spacing: 4) {
        Image(systemName: "clock.arrow.circlepath")
        Text("复位")
    }
    .font(.subheadline)
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .background(Color.accentColor.opacity(0.1))
    .foregroundColor(.accentColor)
    .cornerRadius(6)
}
.buttonStyle(.plain)
```

### 5) Form reset after successful save
```swift
// File: Thread_Ver_0/RecordFormView.swift
// Function: handleConfirm()
// Behavior: After saving, reset states and clear manual flag.

// 清空表单
Debugger.log("清空表单")
detailText = ""
selectedType = .cue
isProgrammaticDateChange = true
selectedDate = Date()
DispatchQueue.main.async { isProgrammaticDateChange = false }
userAdjustedTime = false
```

## Behavior Overview
| Scenario | Result |
|----------|--------|
| First enter Record tab | Time auto-refreshes (userAdjustedTime = false) |
| User adjusts DatePicker | Auto-refresh disabled for future tab switches |
| User taps "复位" | Time set to now; future tab switches re-enable auto-refresh |
| Tab switch back (no manual change yet) | Refreshes time |
| Tab switch back (after manual change) | Keeps user-set time |
| After save | Time resets to now and auto-refresh restored |

## Potential Enhancements
- Add a subtle label near the reset button: “复位后将恢复自动更新时间”.
- Provide a visual indicator (e.g., a dot or icon) when in manual mode.
- Allow user to lock a specific timestamp until manually unlocked.

## Test Checklist
1. Enter Record tab: observe time set to now.
2. Change time in DatePicker: switch tabs away and back; time persists.
3. Tap “复位”: time updates; switch away/back; time auto-refreshes.
4. Save a record: time resets and auto-refresh restored.

## Notes
- No changes were required in `ContentView.swift` beyond existing refreshTrigger mechanism.
- Logic is isolated to `RecordFormView.swift` for simplicity.

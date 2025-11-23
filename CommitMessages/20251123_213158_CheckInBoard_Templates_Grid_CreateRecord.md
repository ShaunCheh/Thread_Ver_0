# CheckInBoard: Templates grid and one-tap create Record

- Timestamp: 2025-11-23 21:31:58
- Scope: `Thread_Ver_0/CheckInBoardView.swift`, `Thread_Ver_0/ContentView.swift`, uses `Thread_Ver_0/Core/CheckInTemplates.swift`, `Thread_Ver_0/Core/Thread.swift`, `Thread_Ver_0/Record.swift`, `Thread_Ver_0/Record.swift:RecordFileWriter`

## Summary
- 新增“打卡”页（CheckInBoardView）：
  - 从文件夹 `checkInTemplates.json` 加载打卡模版（`CheckInTemplate`）。
  - 支持新增模版（Sheet 表单，线程从 `Threads.json` 载入，保存回 `checkInTemplates.json`）。
  - 在页面下方以 LazyVGrid 每行两个展示已有模版；点击某模版后即“打卡”：生成一条 `Record` 并追加至文件夹 `defaultStore1.txt`。
- 更新主 Tab：第三个 Tab 为“打卡”。

## Key Code

### 1) 模版加载/保存与线程加载
```swift
// File: Thread_Ver_0/CheckInBoardView.swift
// Type: fileprivate struct CheckInDataStore
// Purpose: Load/Save check-in templates and load threads (from folder).
static func loadTemplates() -> [CheckInTemplate] { ... }
static func saveTemplates(_ templates: [CheckInTemplate]) { ... }
static func loadThreads() -> [Thread] { ... }
```

### 2) 页面主视图（模版选择 + 新增模版 + 模版网格）
```swift
// File: Thread_Ver_0/CheckInBoardView.swift
// Type: struct CheckInBoardView: View
// Purpose: Show template picker, add-template sheet, and 2-column grid of templates.
var body: some View {
    VStack(alignment: .leading, spacing: 16) {
        // 模版下拉选择
        Picker("选择模版", selection: Binding(...)) {
            ForEach(templates) { tpl in
                Text(templateDisplayName(tpl)).tag(tpl.id)
            }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: 320)

        // 新增模版按钮（弹 Sheet）
        Button(action: { showingAddSheet = true }) {
            Label("新增模版", systemImage: "plus.circle.fill")
                .font(.headline)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.accentColor)
                .foregroundColor(.white)
                .cornerRadius(8)
        }
        .buttonStyle(.plain)

        // 模版网格（每行两个）
        LazyVGrid(columns: gridColumns, spacing: 12) {
            ForEach(templates) { tpl in
                Button(action: { createRecord(from: tpl) }) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tpl.name).font(.headline).lineLimit(2)
                        Text(threadTitle(for: tpl.thread)).font(.caption).foregroundColor(.secondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.gray.opacity(0.08))
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.15), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
    .sheet(isPresented: $showingAddSheet) { ... } // 新增模版表单
}
```

### 3) 新增模版（线程来自 Threads.json）
```swift
// File: Thread_Ver_0/CheckInBoardView.swift
// Func: addNewTemplate()
// Purpose: Save a new CheckInTemplate(name + threadUUID) into checkInTemplates.json.
private func addNewTemplate() {
    let name = newTemplateName.trimmingCharacters(in: .whitespaces)
    guard !name.isEmpty, let threadUUID = newTemplateThreadUUID else { return }
    let iso = ISO8601DateFormatter().string(from: Date())
    let newTpl = CheckInTemplate(uuid: UUID().uuidString, createdAt: iso, thread: threadUUID, name: name)
    templates.append(newTpl)
    CheckInDataStore.saveTemplates(templates)
    selectedTemplateID = newTpl.id
    // 重置输入
    newTemplateName = ""
    newTemplateThreadUUID = threads.first?.uuid
    showingAddSheet = false
}
```

### 4) 点击模版生成一条 Record 并持久化
```swift
// File: Thread_Ver_0/CheckInBoardView.swift
// Func: createRecord(from:)
// Purpose: When a template is tapped, create a move-type Record and append to folder defaultStore1.txt.
private func createRecord(from template: CheckInTemplate) {
    let record = Record(
        type: .move,                // 固定 move
        detail: template.name,      // detail = 模版名称
        customDate: Date(),         // time = yyyyMMdd_HHmmss（内部格式化）
        preceding: nil,
        attachments: nil,
        threadRefs: [template.thread]  // thread = 模版的 thread（以 threadRefs 形式保存）
    )
    let result = RecordFileWriter.appendRecordToFolderStore(record)
    switch result {
    case .success: Debugger.success("⏱️ CheckIn: 已写入 defaultStore1.txt")
    case .failure(let error): Debugger.error("⏱️ CheckIn: 写入失败 \(error.localizedDescription)")
    }
}
```

### 5) TabView 第三位为“打卡”
```swift
// File: Thread_Ver_0/ContentView.swift
// Func: body (TabView)
// Purpose: Insert CheckInBoardView as the 3rd tab.
CheckInBoardView()
    .tabItem { Label("打卡", systemImage: "checkmark.circle") }
    .tag(MainTab.checkin)
```

## Types Referenced
- `CheckInTemplate`（`Core/CheckInTemplates.swift`）: 模版结构（uuid/createdAt/thread/name）。
- `Thread`（`Core/Thread.swift`）: 线程结构（uuid/title/createdAt）。
- `Record`（`Record.swift`）: 记录结构；本次创建仅使用 uuid、time（内部格式化）、type(.move)、detail(=模版名)、threadRefs(含模版 thread)。
- `RecordFileWriter.appendRecordToFolderStore(_:)`（`Record.swift` 内部）: 以 JSON 数组形式写入/更新 `defaultStore1.txt`。*** End Patch


# Thread Form & Store Integration (Threads.json)

- Timestamp: 2025-11-22 10:38:29
- Scope: `Thread_Ver_0/Core/Thread.swift`, `Thread_Ver_0/ThreadFormView.swift`, `Thread_Ver_0/ContentView.swift`

## Summary
- 对 `Thread` 模型扩展 `Identifiable` 与便捷初始化/时间格式化逻辑。
- 新增 `ThreadStore`，沿用 Record 的 bookmark/安全作用域流程，将线程列表序列化到选定文件夹的 `Threads.json`。
- 新增 `ThreadFormView`：输入标题、保存 Thread、显示现有线程列表。
- 更新主 Tab 视图，在“文件”页之前插入 Thread 页面。

## Key Changes

### 1) Thread 模型与存储逻辑
```swift
// File: Thread_Ver_0/Core/Thread.swift
// Func: ThreadStore.loadThreads() / append(thread:)
// Purpose: Read/Write Threads.json inside the selected folder with security-scope handling.
enum ThreadStore {
    private static let fileName = "Threads.json"
    ...
    static func loadThreads() -> Result<[Thread], ThreadStoreError> { ... }
    static func append(thread: Thread) -> Result<Void, ThreadStoreError> { ... }
}
```

### 2) Thread 表单视图
```swift
// File: Thread_Ver_0/ThreadFormView.swift
// Func: saveThread(), loadThreads()
// Purpose: Provide a SwiftUI form allowing users to enter thread titles, persist to Threads.json,
//          and display the current list using ThreadStore.
struct ThreadFormView: View {
    ...
    private func saveThread() { ... }
    private func loadThreads() { ... }
}
```

### 3) 主界面 Tab 添加 Thread 页
```swift
// File: Thread_Ver_0/ContentView.swift
// Func: body (TabView)
// Purpose: Insert ThreadFormView between the viewer and files tabs for quick thread creation.
ThreadFormView()
    .tabItem { Label("Thread", systemImage: "text.badge.plus") }
    .tag(MainTab.thread)
```

## Behavior
- 在“Thread”页输入标题并保存，即可在所选文件夹生成/更新 `Threads.json`。
- Thread 列表会随保存或刷新按钮更新，展示所有已记录线程（时间戳自动格式化）。
- 页面访问与文件读写遵循项目现有的安全作用域/bookmark 流程，确保与 Record 逻辑一致。



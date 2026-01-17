20260117_195807_RecordList_Thread_类型筛选

## 变更目标

- **在记录列表顶部增加筛选条件**：
  - **Thread 选择**：全部 / 某一个 Thread
  - **类型选择**：全部 / cue / move
- **下方列表内容随选择实时变化**：对 `records` 做过滤后再传入 `EventList`

## 影响范围

- **仅修改**：`Thread_Ver_0/RecordList.swift`
- **数据来源**：
  - `ThreadStore.loadThreads()`：读取 `Threads.json` 生成 Thread 下拉选项
  - `defaultStore1.txt`：读取 `Record` 数组作为记录列表数据源

## 关键实现点

- **状态**：
  - `selectedThreadUUID: String?`：`nil` 表示全部 Thread
  - `selectedRecordType: Record.RecordType?`：`nil` 表示全部类型
- **过滤逻辑**：在 `filteredRecords` 中同时考虑 Thread 与类型两个条件
- **UI**：两个 `Picker(.menu)` 放在同一个 `HStack` 中，右侧保留刷新按钮

## 关键代码摘录

```swift
// Thread_Ver_0/RecordList.swift
// struct RecordList: View
// 功能：为 RecordList 增加 Thread + 类型 两级筛选状态，并提供 filteredRecords 供列表渲染使用。
@State private var records: [Record] = []
@State private var threads: [Thread] = []
/// nil 表示“全部”
@State private var selectedThreadUUID: String? = nil
/// nil 表示“全部”
@State private var selectedRecordType: Record.RecordType? = nil

// func filteredRecords (computed var)
// 功能：根据 selectedThreadUUID / selectedRecordType 对 records 做过滤，返回给 EventList 渲染。
private var filteredRecords: [Record] {
    records.filter { record in
        let threadOK: Bool = {
            guard let selected = selectedThreadUUID else { return true }
            return (record.threadRefs ?? []).contains(selected)
        }()

        let typeOK: Bool = {
            guard let selected = selectedRecordType else { return true }
            return record.type == selected
        }()

        return threadOK && typeOK
    }
}
```

```swift
// Thread_Ver_0/RecordList.swift
// var body: some View
// 功能：顶部同一行提供两个下拉 Picker（Thread / 类型），并保持刷新按钮在右侧。
HStack {
    Picker("Thread", selection: $selectedThreadUUID) {
        Text("全部").tag(String?.none)
        ForEach(threads) { thread in
            Text(thread.title).tag(String?.some(thread.uuid))
        }
    }
    .pickerStyle(.menu)
    .font(.title)
    .fontWeight(.bold)

    Picker("类型", selection: $selectedRecordType) {
        Text("全部").tag(Record.RecordType?.none)
        Text("cue").tag(Record.RecordType?.some(.cue))
        Text("move").tag(Record.RecordType?.some(.move))
    }
    .pickerStyle(.menu)
    .font(.subheadline)

    Spacer()

    Button(action: loadRecords) {
        Label(isLoading ? "加载中..." : "刷新", systemImage: "arrow.clockwise")
            .font(.subheadline)
    }
}
```

```swift
// Thread_Ver_0/RecordList.swift
// func loadThreads()
// 功能：从 Threads.json 加载 threads，并在选中项失效时回退到“全部”。
private func loadThreads() {
    DispatchQueue.global(qos: .userInitiated).async {
        let result = ThreadStore.loadThreads()
        DispatchQueue.main.async {
            switch result {
            case .success(let loadedThreads):
                self.threads = loadedThreads
                if let selected = self.selectedThreadUUID,
                   !loadedThreads.contains(where: { $0.uuid == selected }) {
                    self.selectedThreadUUID = nil
                }
            case .failure:
                self.threads = []
                self.selectedThreadUUID = nil
            }
        }
    }
}
```

```swift
// Thread_Ver_0/RecordList.swift
// GeometryReader -> EventList(records:)
// 功能：将过滤后的 filteredRecords 传给 EventList，实现列表内容随筛选变化。
#if os(iOS)
EventList(records: filteredRecords, height: availableHeight, scrollMultiplier: 1.0)
#elseif os(macOS)
EventList(records: filteredRecords, scrollMultiplier: 10.0)
#endif
```


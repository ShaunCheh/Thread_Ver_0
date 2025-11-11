# Switch to Folder-based Save (defaultStore1.txt)

- Timestamp: 2025-11-11 17:35:38
- Purpose: Save records into a JSON array file `defaultStore1.txt` under the selected folder, instead of requiring a single selected file.
- Scope: `Thread_Ver_0/RecordFormView.swift`, `Thread_Ver_0/Record.swift`

## Summary
- RecordFormView now requires a selected folder and writes to `defaultStore1.txt` inside that folder.
- Verification after save reads and decodes the JSON array from `defaultStore1.txt` to display total records and bytes.
- appendRecordToFolderStore is made public so it can be called directly by the form.

## Changes

### 1) Update handleConfirm to rely on selected folder
```swift
// File: Thread_Ver_0/RecordFormView.swift
// Function: handleConfirm()
// Feature: Use selected folder + defaultStore1.txt instead of a single selected file.

// 检查是否选择了文件夹（改为基于文件夹下的默认文件保存）
Debugger.log("检查是否选择了文件夹...")
guard let folderPath = Config.shared.selectedFolderPath else {
    Debugger.error("未选择文件夹")
    alertTitle = "未选择文件夹"
    alertMessage = "请先选择一个文件夹用于保存记录（将在该文件夹下的 defaultStore1.txt 中保存）"
    showingAlert = true
    return
}
Debugger.success("文件夹已选择: \(folderPath)")

// 写入文件（仅写入：所选文件夹下的 defaultStore1.txt，使用 JSON 数组格式）
Debugger.log("调用 RecordFileWriter.appendRecordToFolderStore...")
let result = RecordFileWriter.appendRecordToFolderStore(record)

switch result {
case .success:
    // 验证文件内容（读取文件夹下的 defaultStore1.txt 并展示记录总数）
    do {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("验证时无法获取文件夹URL")
            alertTitle = "保存成功"
            alertMessage = "记录已成功追加到文件夹\n路径: \(folderPath)\n文件: defaultStore1.txt"
            showingAlert = true
            detailText = ""
            selectedType = .cue
            return
        }
        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer { if didStartAccessing { folderURL.stopAccessingSecurityScopedResource() } }
        let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        let data = content.data(using: .utf8) ?? Data()
        let records = try JSONDecoder().decode([Record].self, from: data)
        alertTitle = "保存成功 ✅"
        alertMessage = """
        记录已成功追加到文件夹
        路径: \(folderPath)
        文件: defaultStore1.txt
        当前共有 \(records.count) 条记录
        文件大小: \(content.count) 字节
        """
    } catch {
        Debugger.error("验证文件时出错: \(error)")
        alertTitle = "保存成功"
        alertMessage = "记录已成功追加到文件夹\n路径: \(folderPath)\n文件: defaultStore1.txt"
    }
    showingAlert = true
    // 清空表单
    detailText = ""
    selectedType = .cue
    selectedDate = Date()
case .failure(let error):
    Debugger.error("=== 记录保存失败！===")
    Debugger.error("错误: \(error.localizedDescription)")
    alertTitle = "保存失败"
    alertMessage = error.localizedDescription
    showingAlert = true
}
```

### 2) Make folder writer public
```swift
// File: Thread_Ver_0/Record.swift
// Type: RecordFileWriter
// Function: appendRecordToFolderStore(_:)
// Feature: Expose to allow direct folder-only writes.

/// 追加记录到已选择文件夹中的 defaultStore1.txt（JSON数组格式）
/// - Note: 原先为私有，现公开以允许在未选择具体文件时直接写入文件夹默认存储。
static func appendRecordToFolderStore(_ record: Record) -> Result<Void, RecordError> {
    // ... existing implementation ...
}
```

## Behavior
- If no folder is selected, the form shows an alert and aborts.
- On success, the app reads back `defaultStore1.txt` to show total record count and file size.

## Test Steps
1) 在“文件”页选择文件夹。
2) 切换到“记录”页，输入内容，点击 Confirm。
3) 切换至“查看/列表”或用 Finder 打开 defaultStore1.txt，确认内容更新；多次提交记录后计数递增。

## Notes
- `defaultStore1.txt` 文件名后续可参数化存入 Config。
- 列表/查看页若需自动刷新，可以监听保存完成事件或基于文件变更通知触发刷新。

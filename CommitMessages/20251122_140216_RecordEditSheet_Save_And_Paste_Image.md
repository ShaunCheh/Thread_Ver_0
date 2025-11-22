# RecordEditSheet: Persist edits and add “Paste Image” on iOS

- Timestamp: 2025-11-22 14:02:16
- Scope: `Thread_Ver_0/RecordEditSheet.swift`, minor indentation in `Thread_Ver_0/EventMap/EventList.swift`

## Summary
- 详情页（RecordEditSheet）支持保存：点击“完成”后，将当前编辑（类型、详情、附件）写回所选文件夹的 `defaultStore1.txt`（JSON 数组）并按 `uuid` 覆盖对应记录。
- 新增“粘贴图片”按钮（iOS）：从系统剪贴板读取图片，保存到 `img/` 后把图片 ID（时间戳）加入该条记录的附件，随“完成”一并持久化。
- 同步微调 `EventList` 新增参数与 `.sheet` 的缩进，保持链式调用风格一致性（功能不变）。

## Key Code

### 1) 保存编辑（持久化到 defaultStore1.txt）
```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: saveEditsAndDismiss() / persistEdits()
// Purpose: Save edited record (type/detail/attachments) back into defaultStore1.txt; replace by uuid.
private func saveEditsAndDismiss() {
    switch persistEdits() {
    case .success:
        Debugger.success("🧵 记录保存成功 uuid=\\(record.uuid)")
    case .failure(let error):
        Debugger.error("🧵 记录保存失败: \\(error.localizedDescription)")
    }
    onDone()
    dismiss()
}

private func persistEdits() -> Result<Void, Error> {
    guard let folderURL = Config.shared.getAccessibleFolderURL() else {
        return .failure(NSError(domain: "RecordEdit", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法获取文件夹URL"]))
    }
    let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
    defer { if didStartAccessing { folderURL.stopAccessingSecurityScopedResource() } }

    let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
    var records: [Record] = []
    if FileManager.default.fileExists(atPath: fileURL.path) {
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        if let data = content.data(using: .utf8), !content.isEmpty {
            records = try JSONDecoder().decode([Record].self, from: data)
        }
    }

    // Replace by uuid or append if not found
    let updated = Record(
        uuid: record.uuid,
        time: record.time,
        type: selectedType,
        detail: detailText,
        preceding: record.preceding,
        attachments: attachments.isEmpty ? nil : attachments,
        threadRefs: record.threadRefs
    )
    if let idx = records.firstIndex(where: { $0.uuid == record.uuid }) {
        records[idx] = updated
    } else {
        records.append(updated)
    }

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(records)
    try String(data: data, encoding: .utf8)!.write(to: fileURL, atomically: true, encoding: .utf8)
    return .success(())
}
```

### 2) 粘贴并保存图片（iOS）
```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: pasteImageFromClipboard()
// Purpose: Read image from UIPasteboard, save via RecordFileWriter.saveImage and append to attachments.
private func pasteImageFromClipboard() {
    guard let image = UIPasteboard.general.image else {
        Debugger.log("🖼️ 剪贴板中没有图片"); return
    }
    guard let pngData = image.pngData() else {
        Debugger.error("🖼️ 无法从剪贴板图片获取PNG数据"); return
    }
    let timestamp = currentTimestamp()
    let saveResult = RecordFileWriter.saveImage(pngData, timestamp: timestamp)
    switch saveResult {
    case .success(let imageId):
        attachments.append(imageId)
        Debugger.success("🖼️ 粘贴图片已保存并加入附件: \\(imageId)")
    case .failure(let error):
        Debugger.error("🖼️ 粘贴图片保存失败: \\(error.localizedDescription)")
    }
}
```

### 3) UI 入口（iOS）
```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Location: Section(header: Text("附件"))
// Purpose: Provide the “Paste Image” button in the form on iOS.
Section(header: Text("附件")) {
    HStack {
        Text("数量: \\(attachments.count)").foregroundColor(.secondary)
        Spacer()
        Button { pasteImageFromClipboard() } label: {
            HStack(spacing: 6) { Image(systemName: "photo.on.rectangle.angled"); Text("粘贴图片") }
        }
        .buttonStyle(.bordered)
    }
}
```

## Notes
- 保存逻辑使用现有 bookmark/安全域访问流程（与 Record 写入一致）。
- 记录替换按 `uuid` 匹配；若当前文件中不存在则追加（容错）。
- 图片保存沿用 `RecordFileWriter.saveImage` 并写入 `img/`；最终附件 ID 会随“完成”一起持久化。*** End Patch


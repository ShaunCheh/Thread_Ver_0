# 20260226_124211_RecordEditSheet_更新时间未生效_根因是列表未刷新_以及保存失败提示

> 时间戳来自系统命令：`date +"%Y%m%d_%H%M%S"`  
> 本文记录：iOS 编辑 Sheet（`RecordEditSheet`）中修改时间后“看起来没有保存”的排查结论与修复：**文件已写入但列表未刷新导致 UI 仍显示旧数据**；并补上“保存失败不关闭 + 弹窗提示”避免误判。

---

## 1. 现象

- 在 `RecordEditSheet` 中修改“时间”（含秒），点击右上角“完成”退出后，回到列表看到时间仍是旧的，像“没有保存”。

---

## 2. 根因（非数据没写，而是 UI 没刷新）

### 2.1 列表数据源

`RecordList.loadRecords()` 从文件夹中的 `defaultStore1.txt` 读取并解析 JSON，更新内存 `records` 后重新渲染列表。

```swift
// File: Thread_Ver_0/RecordList.swift
// Func: loadRecords()
// 说明：列表真正渲染用的是内存中的 self.records（来自 defaultStore1.txt 的解析结果）
let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
let content = try String(contentsOf: fileURL, encoding: .utf8)
let loadedRecords = try JSONDecoder().decode([Record].self, from: content.data(using: .utf8)!)
DispatchQueue.main.async {
    self.records = loadedRecords
}
```

### 2.2 编辑页保存逻辑

`RecordEditSheet.persistEdits()` 会把更新写回 `defaultStore1.txt`，包括新时间：

```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: persistEdits()
let updated = Record(
    uuid: record.uuid,
    time: formatDateToRecordTime(selectedDate), // ✅ 写入新时间
    type: selectedType,
    detail: detailText,
    preceding: record.preceding,
    attachments: attachments.isEmpty ? nil : attachments,
    threadRefs: record.threadRefs
)
// ... 重新编码 records 数组并写回 defaultStore1.txt
```

### 2.3 关键缺口：保存成功后没有触发列表刷新

`EventList` 展示编辑 sheet 的 `onDone` 回调 **此前只打日志**，没有调用 `RecordList.loadRecords()`，所以列表仍用旧的内存 `records` 渲染，导致“看起来没保存”。

---

## 3. 修复

### 3.1 保存成功后触发列表刷新（根因级修复）

在 `EventList` 的编辑 sheet 回调里，调用 `onRefreshRequested`（由 `RecordList` 传入，实际执行 `loadRecords()`）。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Func: EventList.body (iOS) -> .sheet(item: $editingRecord)
RecordEditSheet(record: record) {
    // onDone：编辑保存成功后触发刷新
    DispatchQueue.main.async {
        self.onRefreshRequested?() // => RecordList.loadRecords()
    }
}
```

### 3.2 保存失败不再自动关闭，并弹窗提示

避免“写入失败但 sheet 关闭了”造成误判。

```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: saveEditsAndDismiss()
switch persistEdits() {
case .success:
    onDone()
    dismiss()
case .failure(let error):
    saveErrorMessage = error.localizedDescription
    isSaveErrorAlertPresented = true // ✅ 不 dismiss
}
```

---

## 4. 修改前 vs 修改后

### 4.1 修改前

- `RecordEditSheet` 保存成功/失败都会 `dismiss()`（失败也会关闭）。
- `EventList` 的 `onDone` 仅日志，不刷新列表内存数据。

### 4.2 修改后

- 保存成功：`onDone()` -> `EventList` 触发 `onRefreshRequested()` -> `RecordList.loadRecords()` 重新读取 `defaultStore1.txt` -> 列表展示新时间。
- 保存失败：Sheet 不关闭，弹窗提示错误原因。


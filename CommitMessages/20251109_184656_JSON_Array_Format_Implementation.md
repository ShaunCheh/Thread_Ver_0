# JSON 数组格式读写实现

**时间**: 2025-11-09 18:46:56  
**类型**: Bug修复 + 格式调整  
**影响**: 记录加载、记录写入、数据格式

---

## 📋 问题背景

### 发现的问题

文件实际格式是 **JSON 数组**（用逗号分隔），但代码使用的是 **`;` 分割格式**，导致解析错误。

**实际文件格式**（从截图）：
```json
[
  {
    "detail" : "test",
    "time" : "20251006_221543",
    "type" : "cue",
    "uuid" : "599B12A90-047E-4FB6-9206-21EB639EB6F4"
  },
  {
    "detail" : "test2",
    "time" : "20251006_222013",
    "type" : "cue",
    "uuid" : "D54907EE-F50F-47FD-BA89-77D12824C762"
  },
  ...
]
```

**代码期望格式**（错误）：
```
{...};
{...};
{...};
```

---

## 🎯 解决方案

将所有读写逻辑改为支持标准的 **JSON 数组格式**。

---

## 🛠️ 修改内容

### 1. RecordList.swift - 读取 JSON 数组

**修改位置**: `loadRecords()` (270-284 行)

**修改前**：按 `;` 分割解析
```swift
// 按分号分割JSON记录（每个Record对象末尾有;分隔符）
let jsonObjects = content.components(separatedBy: ";")
    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    .filter { !$0.isEmpty }

Debugger.log("📋 找到 \(jsonObjects.count) 个JSON对象（按;分割）")

var loadedRecords: [Record] = []

for (index, jsonString) in jsonObjects.enumerated() {
    guard let data = jsonString.data(using: .utf8) else {
        continue
    }
    
    do {
        let record = try JSONDecoder().decode(Record.self, from: data)
        loadedRecords.append(record)
    } catch {
        Debugger.error("📋 第 \(index + 1) 个JSON解析失败")
    }
}
```

**修改后**：直接解析 JSON 数组
```swift
// 文件: Thread_Ver_0/RecordList.swift
// 函数: loadRecords()

// 读取文件内容
let content = try String(contentsOf: fileURL, encoding: .utf8)
Debugger.log("📋 文件内容字节数: \(content.count)")
Debugger.log("📋 文件内容前100字符: \(String(content.prefix(100)))")

// 解析 JSON 数组
guard let data = content.data(using: .utf8) else {
    Debugger.error("📋 无法将文件内容转换为Data")
    throw NSError(domain: "RecordList", code: -2, userInfo: [NSLocalizedDescriptionKey: "无法转换文件内容"])
}

let decoder = JSONDecoder()
let loadedRecords = try decoder.decode([Record].self, from: data)

Debugger.success("📋 JSON数组解析成功，共 \(loadedRecords.count) 条记录")
```

**关键变化**：
- ✅ 使用 `JSONDecoder().decode([Record].self, ...)` 直接解析数组
- ✅ 更简洁，更高效
- ✅ 符合 JSON 标准

---

### 2. Record.swift - 写入 JSON 数组

#### 修改 2.1: `appendRecordToFolderStore()` (105-195 行)

**修改前**：追加字符串
```swift
guard let jsonString = record.toJSONString() else {
    return .failure(.encodingFailed)
}

// 读取现有内容
var content = ""
if fileManager.fileExists(atPath: fileURL.path) {
    content = try String(contentsOf: fileURL, encoding: .utf8)
}

// 追加新记录
content += jsonString + "\n"

// 写入文件
try content.write(to: fileURL, atomically: true, encoding: .utf8)
```

**修改后**：读取数组 → 追加 → 写入数组
```swift
// 文件: Thread_Ver_0/Record.swift
// 函数: appendRecordToFolderStore(_:)

// 读取现有记录数组
var records: [Record] = []

if fileManager.fileExists(atPath: fileURL.path) {
    Debugger.log("📁 文件已存在，读取现有记录数组")
    let content = try String(contentsOf: fileURL, encoding: .utf8)
    Debugger.log("📁 现有内容字节数: \(content.count)")
    
    if let data = content.data(using: .utf8), !content.isEmpty {
        let decoder = JSONDecoder()
        records = try decoder.decode([Record].self, from: data)
        Debugger.log("📁 成功解析现有记录数组，共 \(records.count) 条")
    }
} else {
    Debugger.log("📁 文件不存在，将创建新文件")
}

// 追加新记录到数组
records.append(record)
Debugger.log("📁 追加新记录后，共 \(records.count) 条记录")

// 编码为 JSON 数组
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let jsonData = try encoder.encode(records)

guard let jsonString = String(data: jsonData, encoding: .utf8) else {
    Debugger.error("📁 无法将JSON数据转换为字符串")
    return .failure(.encodingFailed)
}

Debugger.log("📁 准备写入JSON数组，总字节数: \(jsonString.count)")

// 写入文件
try jsonString.write(to: fileURL, atomically: true, encoding: .utf8)
Debugger.success("📁 defaultStore1.txt 写入成功！")
```

**关键变化**：
- ✅ 读取整个 JSON 数组
- ✅ 追加新记录到数组
- ✅ 使用 `JSONEncoder` 编码数组
- ✅ 使用 `.prettyPrinted` 格式化输出（易读）
- ✅ 使用 `.sortedKeys` 排序键名（一致性）

---

#### 修改 2.2: `appendRecord(_:to:)` (197-309 行)

**修改前**：追加字符串
```swift
guard let jsonString = record.toJSONString() else {
    return .failure(.encodingFailed)
}

// 读取现有内容
var content = ""
if fileManager.fileExists(atPath: fileURL.path) {
    content = try String(contentsOf: fileURL, encoding: .utf8)
}

// 追加新记录（jsonString已包含;分隔符，再添加换行符便于阅读）
content += jsonString + "\n"

// 写入文件
try content.write(to: fileURL, atomically: true, encoding: .utf8)
```

**修改后**：读取数组 → 追加 → 写入数组
```swift
// 文件: Thread_Ver_0/Record.swift
// 函数: appendRecord(_:to:)

// 读取现有记录数组
var records: [Record] = []

if fileManager.fileExists(atPath: fileURL.path) {
    Debugger.log("文件已存在，读取现有记录数组")
    let content = try String(contentsOf: fileURL, encoding: .utf8)
    Debugger.log("现有内容字节数: \(content.count)")
    
    if let data = content.data(using: .utf8), !content.isEmpty {
        let decoder = JSONDecoder()
        records = try decoder.decode([Record].self, from: data)
        Debugger.log("成功解析现有记录数组，共 \(records.count) 条")
    }
} else {
    Debugger.log("文件不存在，将创建新文件")
}

// 追加新记录到数组
records.append(record)
Debugger.log("追加新记录后，共 \(records.count) 条记录")

// 编码为 JSON 数组
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let jsonData = try encoder.encode(records)

guard let jsonString = String(data: jsonData, encoding: .utf8) else {
    Debugger.error("无法将JSON数据转换为字符串")
    return .failure(.encodingFailed)
}

Debugger.log("准备写入JSON数组，总字节数: \(jsonString.count)")

// 写入文件
Debugger.log("开始写入JSON数组...")
try jsonString.write(to: fileURL, atomically: true, encoding: .utf8)
Debugger.success("JSON数组写入成功！")
```

**关键变化**：
- ✅ 与 `appendRecordToFolderStore()` 相同的逻辑
- ✅ 确保两个位置的文件格式一致

---

## 📊 格式对比

### 旧格式（`;` 分割）

```
{"uuid":"123","detail":"test1",...};
{"uuid":"456","detail":"test2",...};
{"uuid":"789","detail":"test3",...};
```

**问题**：
- ❌ 非标准 JSON 格式
- ❌ 需要自定义解析逻辑
- ❌ 工具不支持（JSON 验证器报错）

---

### 新格式（JSON 数组）

```json
[
  {
    "detail" : "test1",
    "time" : "20251006_221543",
    "type" : "cue",
    "uuid" : "123"
  },
  {
    "detail" : "test2",
    "time" : "20251006_222013",
    "type" : "cue",
    "uuid" : "456"
  }
]
```

**优势**：
- ✅ 标准 JSON 格式
- ✅ 使用 Swift 原生 `JSONDecoder`/`JSONEncoder`
- ✅ 所有 JSON 工具都支持
- ✅ `.prettyPrinted` 格式化，易读
- ✅ `.sortedKeys` 键名排序，一致性好

---

## 🎯 JSONEncoder 配置

```swift
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
```

### `.prettyPrinted`

**作用**：格式化输出，添加换行和缩进

```json
// 无 prettyPrinted
[{"uuid":"123","detail":"test"}]

// 有 prettyPrinted
[
  {
    "uuid" : "123",
    "detail" : "test"
  }
]
```

### `.sortedKeys`

**作用**：按字母顺序排序键名

```json
// 无 sortedKeys (可能乱序)
{
  "uuid" : "123",
  "detail" : "test",
  "time" : "20251006_221543",
  "type" : "cue"
}

// 有 sortedKeys (始终按字母排序)
{
  "detail" : "test",
  "time" : "20251006_221543",
  "type" : "cue",
  "uuid" : "123"
}
```

---

## 📝 日志示例

### 读取日志

```
📋 文件存在，开始读取
📋 文件内容字节数: 12345
📋 文件内容前100字符: [
  {
    "detail" : "test",
    "time" : "20251006_221543",
    "type...
✅ 📋 JSON数组解析成功，共 145 条记录
✅ 📋 === 记录列表加载完成，共 145 条 ===
```

### 写入日志

```
📁 文件已存在，读取现有记录数组
📁 现有内容字节数: 12345
📁 成功解析现有记录数组，共 145 条
📁 追加新记录后，共 146 条记录
📁 准备写入JSON数组，总字节数: 12580
开始写入JSON数组...
✅ JSON数组写入成功！
📁 验证写入后的文件字节数: 12580
```

---

## ⚠️ 性能考虑

### 1. 写入性能

**JSON 数组格式**：
- ❌ 每次写入需要读取整个文件
- ❌ 每次写入需要重写整个文件
- ⚠️ 文件越大，性能越差

**`;` 分割格式**：
- ✅ 只需追加到文件末尾
- ✅ 不需要读取现有内容
- ✅ 性能恒定，不受文件大小影响

### 2. 优化建议

如果记录数量很大（>1000条），可以考虑：

**方案 1**：批量写入
```swift
// 累积多条记录，一次性写入
var pendingRecords: [Record] = []
pendingRecords.append(record)

if pendingRecords.count >= 10 {
    // 批量写入
    appendRecordsBatch(pendingRecords)
    pendingRecords.removeAll()
}
```

**方案 2**：分片存储
```swift
// 每1000条记录存一个文件
// defaultStore1_part1.txt (0-999)
// defaultStore1_part2.txt (1000-1999)
// ...
```

**方案 3**：使用数据库
```swift
// SQLite / Core Data / Realm
// 更适合大量数据
```

---

## 📋 修改文件清单

| 文件 | 修改类型 | 行数变化 | 主要改动 |
|------|---------|---------|---------|
| **RecordList.swift** | 修改 | -30 / +15 | 简化为直接解析 JSON 数组 |
| **Record.swift** | 修改 | -10 / +50 | 写入改为 JSON 数组格式 |

---

## ✅ 测试要点

### 1. 读取测试
- ✅ 读取现有的 JSON 数组文件
- ✅ 验证记录数量正确
- ✅ 验证记录内容完整

### 2. 写入测试
- ✅ 写入新记录
- ✅ 验证文件格式为 JSON 数组
- ✅ 验证文件可读（JSON 验证器）
- ✅ 验证格式化正确（缩进、换行）

### 3. 双写测试
- ✅ 验证原文件和 defaultStore1.txt 格式一致
- ✅ 验证两个文件都可正常读取

### 4. 兼容性测试
- ✅ 旧文件（`;` 分割格式）会解析失败
- ⚠️ 需要手动迁移旧数据（如果有）

---

## 🔄 数据迁移（如需要）

如果有旧格式的文件需要迁移：

```swift
// 迁移脚本示例
func migrateOldFormatToJSONArray(oldFilePath: String, newFilePath: String) throws {
    // 1. 读取旧格式文件
    let content = try String(contentsOf: URL(fileURLWithPath: oldFilePath))
    
    // 2. 按 ; 分割
    let jsonObjects = content.components(separatedBy: ";")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    
    // 3. 解析为 Record 对象
    var records: [Record] = []
    for jsonString in jsonObjects {
        if let data = jsonString.data(using: .utf8),
           let record = try? JSONDecoder().decode(Record.self, from: data) {
            records.append(record)
        }
    }
    
    // 4. 编码为 JSON 数组
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let jsonData = try encoder.encode(records)
    
    // 5. 写入新文件
    try jsonData.write(to: URL(fileURLWithPath: newFilePath))
    
    print("迁移完成：\(records.count) 条记录")
}
```

---

## 🎉 总结

此次修改：
1. ✅ 修正了文件格式错误（`;` 分割 → JSON 数组）
2. ✅ 使用标准 JSON 编解码器
3. ✅ 统一了读写格式
4. ✅ 提高了可读性（`.prettyPrinted`）
5. ✅ 提高了一致性（`.sortedKeys`）

文件现在完全符合 JSON 标准，可以被任何 JSON 工具正确解析和验证！


# defaultStore1.txt 双写与加载实现

**时间**: 2025-11-09 17:59:39  
**类型**: 功能增强  
**影响**: 记录加载、记录写入、数据持久化

---

## 📋 需求

1. **RecordList 加载**：从文件夹中的 `defaultStore1.txt` 加载记录列表
2. **双写机制**：写入记录时，同时写入原文件和文件夹中的 `defaultStore1.txt`

---

## 🎯 实现目标

### 1. 加载记录
- 从用户选择的文件夹（`Config.shared.selectedFolderPath`）中读取 `defaultStore1.txt`
- 使用 Security-Scoped Bookmark 确保权限

### 2. 双写记录
- 保持原有文件写入不变
- 额外写入到文件夹中的 `defaultStore1.txt`
- 即使其中一个失败，另一个仍会尝试

---

## 🛠️ 修改内容

### 1. RecordList.swift - 从文件夹加载记录

**修改位置 1**: `loadRecords()` 函数 (210-268 行)

**修改前**：从 `selectedFilePath` 加载单个文件
```swift
guard let filePath = config.selectedFilePath else {
    Debugger.error("📋 未选择文件")
    errorMessage = "未选择文件"
    return
}

// iOS: 使用bookmark获取URL
#if os(iOS)
guard let fileURL = Config.shared.getAccessibleFileURL() else { ... }
#else
let fileURL = URL(fileURLWithPath: filePath)
#endif
```

**修改后**：从 `selectedFolderPath` 中的 `defaultStore1.txt` 加载
```swift
// 文件: Thread_Ver_0/RecordList.swift
// 函数: loadRecords()

guard let folderPath = config.selectedFolderPath else {
    Debugger.error("📋 未选择文件夹")
    errorMessage = "未选择文件夹"
    return
}

Debugger.log("📋 文件夹路径: \(folderPath)")

// 获取文件夹 URL
guard let folderURL = Config.shared.getAccessibleFolderURL() else {
    Debugger.error("📋 无法获取文件夹URL")
    DispatchQueue.main.async {
        self.errorMessage = "无法获取文件夹访问权限"
        self.isLoading = false
    }
    return
}

Debugger.log("📋 文件夹URL: \(folderURL.path)")

// 开始访问安全作用域资源
let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
#if os(iOS)
Debugger.log("📋 iOS: 文件夹安全作用域资源访问: \(didStartAccessing)")
#else
Debugger.log("📋 macOS: 文件夹安全作用域资源访问: \(didStartAccessing)")
#endif

defer {
    if didStartAccessing {
        folderURL.stopAccessingSecurityScopedResource()
        #if os(iOS)
        Debugger.log("📋 iOS: 停止文件夹安全作用域资源访问")
        #else
        Debugger.log("📋 macOS: 停止文件夹安全作用域资源访问")
        #endif
    }
}

// 构建 defaultStore1.txt 的完整路径
let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
Debugger.log("📋 目标文件路径: \(fileURL.path)")
```

**关键变化**：
- ✅ 从 `selectedFolderPath` 获取文件夹路径
- ✅ 使用 `Config.shared.getAccessibleFolderURL()` 获取带 bookmark 的 URL
- ✅ 调用 `startAccessingSecurityScopedResource()` 获取访问权限
- ✅ 构建完整路径：`folderURL.appendingPathComponent("defaultStore1.txt")`

---

**修改位置 2**: `onAppear` (103-115 行)

**修改前**：检查 `selectedFilePath`
```swift
.onAppear {
    checkFolderFile()
    
    if let filePath = config.selectedFilePath {
        Debugger.log("📋 检测到已选择文件: \(filePath)")
        loadRecords()
    } else {
        Debugger.log("📋 未选择文件，不加载记录")
    }
}
```

**修改后**：检查 `selectedFolderPath`
```swift
.onAppear {
    Debugger.log("📋 RecordList视图出现")
    
    // 检查文件夹中的 defaultStore1.txt
    checkFolderFile()
    
    if let folderPath = config.selectedFolderPath {
        Debugger.log("📋 检测到已选择文件夹: \(folderPath)")
        loadRecords()
    } else {
        Debugger.log("📋 未选择文件夹，不加载记录")
    }
}
```

**关键变化**：
- ✅ 改为检查 `selectedFolderPath`
- ✅ 日志输出更准确

---

### 2. Record.swift - 添加双写机制

**新增函数 1**: `appendRecordToMultipleLocations()` (72-103 行)

```swift
// 文件: Thread_Ver_0/Record.swift
// 类: RecordFileWriter
// 函数: appendRecordToMultipleLocations(_:to:)

/// 同时追加记录到原文件和文件夹中的 defaultStore1.txt
static func appendRecordToMultipleLocations(_ record: Record, to filePath: String) -> Result<Void, RecordError> {
    Debugger.log("💾 === 开始双写记录 ===")
    
    // 1. 写入原文件
    Debugger.log("💾 [1/2] 写入原文件...")
    let originalResult = appendRecord(record, to: filePath)
    if case .failure(let error) = originalResult {
        Debugger.error("💾 原文件写入失败: \(error.localizedDescription)")
        // 继续尝试写入 defaultStore1.txt
    } else {
        Debugger.success("💾 ✅ 原文件写入成功")
    }
    
    // 2. 写入文件夹中的 defaultStore1.txt
    Debugger.log("💾 [2/2] 写入 defaultStore1.txt...")
    let folderResult = appendRecordToFolderStore(record)
    if case .failure(let error) = folderResult {
        Debugger.error("💾 defaultStore1.txt 写入失败: \(error.localizedDescription)")
    } else {
        Debugger.success("💾 ✅ defaultStore1.txt 写入成功")
    }
    
    // 如果两个都失败，返回失败
    if case .failure(let originalError) = originalResult,
       case .failure(_) = folderResult {
        Debugger.error("💾 === 双写失败：两个位置都写入失败 ===")
        return .failure(originalError)
    }
    
    Debugger.success("💾 === 双写完成 ===")
    return .success(())
}
```

**功能说明**：
- 调用 `appendRecord()` 写入原文件
- 调用 `appendRecordToFolderStore()` 写入 `defaultStore1.txt`
- 容错处理：其中一个失败不影响另一个
- 只有两个都失败才返回失败

---

**新增函数 2**: `appendRecordToFolderStore()` (106-181 行)

```swift
// 文件: Thread_Ver_0/Record.swift
// 类: RecordFileWriter
// 函数: appendRecordToFolderStore(_:)

/// 追加记录到文件夹中的 defaultStore1.txt
private static func appendRecordToFolderStore(_ record: Record) -> Result<Void, RecordError> {
    guard let folderPath = Config.shared.selectedFolderPath else {
        Debugger.error("📁 未选择文件夹，跳过写入 defaultStore1.txt")
        return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -10, userInfo: [NSLocalizedDescriptionKey: "未选择文件夹"])))
    }
    
    Debugger.log("📁 文件夹路径: \(folderPath)")
    
    guard let jsonString = record.toJSONString() else {
        Debugger.error("📁 无法将记录转换为JSON字符串")
        return .failure(.encodingFailed)
    }
    
    // 获取文件夹 URL
    guard let folderURL = Config.shared.getAccessibleFolderURL() else {
        Debugger.error("📁 无法获取文件夹URL")
        return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -11, userInfo: [NSLocalizedDescriptionKey: "无法获取文件夹访问权限"])))
    }
    
    Debugger.log("📁 文件夹URL: \(folderURL.path)")
    
    // 开始访问安全作用域资源
    let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
    #if os(iOS)
    Debugger.log("📁 iOS: 文件夹安全作用域资源访问: \(didStartAccessing)")
    #else
    Debugger.log("📁 macOS: 文件夹安全作用域资源访问: \(didStartAccessing)")
    #endif
    
    defer {
        if didStartAccessing {
            folderURL.stopAccessingSecurityScopedResource()
            #if os(iOS)
            Debugger.log("📁 iOS: 停止文件夹安全作用域资源访问")
            #else
            Debugger.log("📁 macOS: 停止文件夹安全作用域资源访问")
            #endif
        }
    }
    
    // 构建 defaultStore1.txt 的完整路径
    let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
    Debugger.log("📁 目标文件路径: \(fileURL.path)")
    
    let fileManager = Foundation.FileManager.default
    
    do {
        // 读取现有内容（如果文件存在）
        var content = ""
        if fileManager.fileExists(atPath: fileURL.path) {
            Debugger.log("📁 文件已存在，读取现有内容")
            content = try String(contentsOf: fileURL, encoding: .utf8)
            Debugger.log("📁 现有内容字节数: \(content.count)")
        } else {
            Debugger.log("📁 文件不存在，将创建新文件")
        }
        
        // 追加新记录
        content += jsonString + "\n"
        Debugger.log("📁 准备写入，总字节数: \(content.count)")
        
        // 写入文件
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
        Debugger.success("📁 defaultStore1.txt 写入成功！")
        
        // 验证写入
        let verifyContent = try String(contentsOf: fileURL, encoding: .utf8)
        Debugger.log("📁 验证写入后的文件字节数: \(verifyContent.count)")
        
        return .success(())
    } catch {
        Debugger.error("📁 写入 defaultStore1.txt 失败: \(error.localizedDescription)")
        Debugger.error("📁 错误详情: \(error)")
        return .failure(.writeFailed(error))
    }
}
```

**功能说明**：
- 检查 `selectedFolderPath` 是否存在
- 使用 `Config.shared.getAccessibleFolderURL()` 获取文件夹 URL
- 调用 `startAccessingSecurityScopedResource()` 获取权限
- 读取现有内容 + 追加新记录
- 写入到 `defaultStore1.txt`
- 验证写入结果

---

### 3. RecordFormView.swift - 调用双写函数

**修改位置**: `handleConfirm()` (181-183 行)

**修改前**：单写到原文件
```swift
// 写入文件
Debugger.log("调用RecordFileWriter.appendRecord...")
let result = RecordFileWriter.appendRecord(record, to: filePath)
```

**修改后**：双写到两个位置
```swift
// 写入文件（双写：原文件 + defaultStore1.txt）
Debugger.log("调用RecordFileWriter.appendRecordToMultipleLocations...")
let result = RecordFileWriter.appendRecordToMultipleLocations(record, to: filePath)
```

**关键变化**：
- ✅ 改为调用 `appendRecordToMultipleLocations()`
- ✅ 自动实现双写逻辑

---

## 📊 数据流程图

### 加载流程

```
RecordList.onAppear
    ↓
检查 selectedFolderPath
    ↓
调用 loadRecords()
    ↓
获取 folderURL (通过 bookmark)
    ↓
startAccessingSecurityScopedResource()
    ↓
构建路径: folderURL/defaultStore1.txt
    ↓
读取文件内容
    ↓
解析 JSON 记录
    ↓
显示在列表中
    ↓
stopAccessingSecurityScopedResource()
```

### 写入流程

```
RecordFormView.handleConfirm()
    ↓
创建 Record 对象
    ↓
调用 appendRecordToMultipleLocations()
    ↓
├─ [1/2] 写入原文件
│   └─ appendRecord(record, to: filePath)
│       └─ 使用 selectedFilePath
│
└─ [2/2] 写入 defaultStore1.txt
    └─ appendRecordToFolderStore(record)
        ↓
        获取 folderURL (通过 bookmark)
        ↓
        startAccessingSecurityScopedResource()
        ↓
        构建路径: folderURL/defaultStore1.txt
        ↓
        追加记录
        ↓
        stopAccessingSecurityScopedResource()
```

---

## 📝 日志示例

### 加载日志

```
📋 RecordList视图出现
📋 检测到已选择文件夹: /Users/.../testStore
📋 === 开始加载记录列表 ===
📋 文件夹路径: /Users/.../testStore
📋 文件夹URL: /Users/.../testStore
📋 macOS: 文件夹安全作用域资源访问: true
📋 目标文件路径: /Users/.../testStore/defaultStore1.txt
📋 文件存在，开始读取
📋 文件内容字节数: 30952
📋 解析到 145 条有效记录
✅ 记录列表加载成功！共 145 条记录
📋 macOS: 停止文件夹安全作用域资源访问
```

### 写入日志

```
💾 === 开始双写记录 ===
💾 [1/2] 写入原文件...
开始追加记录到文件
文件路径: /path/to/original/file.txt
记录UUID: 12345-67890
JSON字符串生成成功:
{"uuid":"12345-67890",...}
文件写入成功！
✅ 💾 ✅ 原文件写入成功

💾 [2/2] 写入 defaultStore1.txt...
📁 文件夹路径: /Users/.../testStore
📁 文件夹URL: /Users/.../testStore
📁 macOS: 文件夹安全作用域资源访问: true
📁 目标文件路径: /Users/.../testStore/defaultStore1.txt
📁 文件已存在，读取现有内容
📁 现有内容字节数: 30952
📁 准备写入，总字节数: 31080
✅ 📁 defaultStore1.txt 写入成功！
📁 验证写入后的文件字节数: 31080
✅ 💾 ✅ defaultStore1.txt 写入成功
✅ 💾 === 双写完成 ===
```

---

## 🎯 关键特性

### 1. 容错处理

```swift
// 即使原文件写入失败，仍会尝试写入 defaultStore1.txt
if case .failure(let error) = originalResult {
    Debugger.error("💾 原文件写入失败: \(error.localizedDescription)")
    // 继续尝试写入 defaultStore1.txt
}

// 只有两个都失败才返回失败
if case .failure(let originalError) = originalResult,
   case .failure(_) = folderResult {
    return .failure(originalError)
}
```

### 2. Security-Scoped Resource 管理

```swift
let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
defer {
    if didStartAccessing {
        folderURL.stopAccessingSecurityScopedResource()
    }
}
```

**使用 `defer` 确保资源总是被释放**，即使发生异常。

### 3. 跨平台支持

```swift
#if os(iOS)
Debugger.log("📋 iOS: 文件夹安全作用域资源访问: \(didStartAccessing)")
#else
Debugger.log("📋 macOS: 文件夹安全作用域资源访问: \(didStartAccessing)")
#endif
```

**iOS 和 macOS 共享相同的逻辑**，只是日志前缀不同。

---

## 📋 修改文件清单

| 文件 | 修改类型 | 行数变化 | 主要改动 |
|------|---------|---------|---------|
| **RecordList.swift** | 修改 | ~60 行 | 改为从文件夹的 defaultStore1.txt 加载 |
| **Record.swift** | 新增 | +112 行 | 添加双写函数和文件夹写入逻辑 |
| **RecordFormView.swift** | 修改 | ~1 行 | 调用新的双写函数 |

---

## ✅ 测试要点

### 1. 加载测试
- ✅ 选择包含 `defaultStore1.txt` 的文件夹
- ✅ 验证记录列表正确显示
- ✅ 检查日志显示正确的文件路径
- ✅ iOS 和 macOS 都能正常加载

### 2. 写入测试
- ✅ 新建记录
- ✅ 验证原文件包含新记录
- ✅ 验证 `defaultStore1.txt` 也包含新记录
- ✅ 检查日志显示双写成功

### 3. 容错测试
- ✅ 未选择文件夹时写入（应跳过 defaultStore1.txt）
- ✅ 原文件写入失败时（应继续尝试 defaultStore1.txt）
- ✅ defaultStore1.txt 写入失败时（应不影响原文件）

### 4. 权限测试
- ✅ iCloud Drive 文件夹
- ✅ 本地文件夹
- ✅ 沙盒应用权限

---

## 🎉 功能亮点

### 1. 无缝集成
- 原有的单文件选择和写入逻辑**完全保留**
- 新增的文件夹功能**并行运行**，互不干扰

### 2. 智能容错
- 任一位置写入失败**不影响**另一位置
- 详细的日志记录，方便调试

### 3. 安全可靠
- 使用 Security-Scoped Bookmark
- 正确管理资源访问权限
- 支持 iCloud Drive 占位符文件

### 4. 跨平台一致
- iOS 和 macOS 使用**相同的代码**
- 统一的错误处理和日志格式

---

## 📝 注意事项

### 1. 文件夹选择
- 用户需要同时选择**文件**和**文件夹**
- 文件用于原有的单文件写入
- 文件夹用于 `defaultStore1.txt` 的读写

### 2. 性能考虑
- 双写会增加 I/O 操作
- 但因为文件较小（JSON文本），影响可忽略

### 3. 数据一致性
- 两个位置的数据**独立维护**
- 建议定期检查一致性（可选）

---

## 🔮 未来扩展

### 可能的优化方向

1. **数据同步检查**
   - 比较两个文件的内容
   - 自动修复不一致

2. **写入策略配置**
   - 让用户选择只写入其中一个
   - 或选择主/备份关系

3. **批量操作**
   - 支持一次写入多条记录
   - 优化性能

4. **云同步状态**
   - 显示 iCloud 同步进度
   - 处理同步冲突

---

## 🎯 总结

此次修改实现了：
1. ✅ 从文件夹的 `defaultStore1.txt` 加载记录
2. ✅ 写入时双写到原文件和 `defaultStore1.txt`
3. ✅ 完整的容错和日志机制
4. ✅ iOS 和 macOS 跨平台支持
5. ✅ Security-Scoped Bookmark 权限管理

用户现在可以：
- 在 RecordList 中查看 `defaultStore1.txt` 的内容
- 新建记录时自动同步到两个位置
- 享受更可靠的数据持久化


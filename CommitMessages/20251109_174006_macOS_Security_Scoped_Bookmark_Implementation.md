# macOS Security-Scoped Bookmark 完整实现

**时间**: 2025-11-09 17:40:06  
**类型**: 功能增强 + Bug修复  
**平台**: macOS  
**影响**: 文件夹选择、iCloud 文件访问、持久化权限

---

## 📋 问题背景

### 发现的问题

1. **macOS 文件不可读**
   - 用户选择 iCloud Drive 中的文件夹后
   - `fileExists()` 返回 true
   - `isReadableFile()` 返回 false（权限不足）

2. **iOS vs macOS 日志差异**
   ```
   iOS 日志:
   ✅ 保存文件夹bookmark数据，大小: 1748 字节
   
   macOS 日志:
   (无 bookmark 相关日志)
   ```

3. **根本原因**
   - iOS 实现了完整的 Security-Scoped Bookmark 机制
   - macOS 只保存了路径字符串，没有创建 bookmark
   - 导致 macOS 无法访问 iCloud 文件（占位符状态）

---

## 🔍 技术原因分析

### Security-Scoped Bookmark 的必要性

在 macOS 沙盒应用中访问 iCloud Drive 文件需要：

1. **Security-Scoped Bookmark**
   - 持久化用户授权的访问权限
   - 应用重启后仍可访问

2. **startAccessingSecurityScopedResource()**
   - 激活 bookmark 的访问权限
   - 触发 iCloud 文件下载（如果是占位符）

3. **stopAccessingSecurityScopedResource()**
   - 释放资源
   - 避免系统资源泄漏

### 原实现的问题

| 步骤 | iOS | macOS | 问题 |
|------|-----|-------|------|
| 选择文件夹 | ✅ | ✅ | 都正常 |
| 创建 bookmark | ✅ | ❌ | macOS 缺失 |
| 保存 bookmark | ✅ | ❌ | macOS 缺失 |
| 从 bookmark 恢复 | ✅ | ❌ | macOS 缺失 |
| 访问资源 | ✅ | ❌ | macOS 缺失 |

---

## 🛠️ 修改内容

### 1. FileManager.swift - macOS 文件夹选择器

**修改**: 在 `selectFolder()` 中创建 Security-Scoped Bookmark

```swift
// 文件: Thread_Ver_0/FileManager.swift
// 函数: selectFolder() - macOS

static func selectFolder() -> String? {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.message = "请选择一个文件夹"
    panel.prompt = "选择"
    
    let response = panel.runModal()
    
    if response == .OK, let url = panel.url {
        Debugger.log("💻 macOS选择器返回文件夹URL: \(url.absoluteString)")
        Debugger.log("💻 文件夹路径: \(url.path)")
        
        // ✅ 创建 security-scoped bookmark
        do {
            Debugger.log("💻 开始创建文件夹bookmark...")
            let bookmarkData = try url.bookmarkData(
                options: .withSecurityScope,  // macOS 需要此选项
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            
            Debugger.success("💻 文件夹Bookmark创建成功，大小: \(bookmarkData.count) 字节")
            
            // 验证文件夹可访问
            let fileManager = Foundation.FileManager.default
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue {
                Debugger.success("💻 文件夹可访问: \(url.path)")
            } else {
                Debugger.error("💻 选择的不是有效的文件夹")
            }
            
            // ✅ 保存 bookmark 到 Config
            Config.shared.folderBookmarkData = bookmarkData
            Debugger.log("💻 文件夹bookmark已保存到Config")
            
            return url.path
        } catch {
            Debugger.error("💻 创建文件夹bookmark失败: \(error.localizedDescription)")
            Debugger.error("💻 错误详情: \(error)")
            
            // 即使 bookmark 创建失败，也尝试使用路径
            Debugger.log("💻 尝试使用路径方式...")
            Config.shared.folderBookmarkData = nil
            return url.path
        }
    }
    
    return nil
}
```

**关键变化**:
- ✅ 使用 `.withSecurityScope` 选项创建 bookmark
- ✅ 保存到 `Config.shared.folderBookmarkData`
- ✅ 添加详细的日志输出

---

### 2. Config.swift - Bookmark 解析

**修改 1**: `getAccessibleFolderURL()` - 统一 iOS 和 macOS 实现

```swift
// 文件: Thread_Ver_0/Config.swift
// 函数: getAccessibleFolderURL()

func getAccessibleFolderURL() -> URL? {
    guard let bookmarkData = folderBookmarkData else {
        Debugger.log("没有文件夹bookmark数据，使用路径创建URL")
        if let path = selectedFolderPath {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
    
    do {
        var isStale = false
        
        #if os(iOS)
        let url = try URL(resolvingBookmarkData: bookmarkData, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
        #else
        // ✅ macOS: 使用 .withSecurityScope 选项
        let url = try URL(resolvingBookmarkData: bookmarkData, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
        #endif
        
        if isStale {
            Debugger.log("⚠️ 文件夹Bookmark已过期，需要重新选择")
        }
        
        Debugger.log("从bookmark解析文件夹URL: \(url.path)")
        return url
    } catch {
        Debugger.error("从bookmark解析文件夹URL失败: \(error.localizedDescription)")
        // 失败时尝试使用路径
        if let path = selectedFolderPath {
            Debugger.log("尝试使用路径创建URL: \(path)")
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}
```

**关键变化**:
- ✅ 移除 `#if os(iOS)` 包裹，两平台共享逻辑
- ✅ macOS 使用 `.withSecurityScope` 选项解析
- ✅ 添加失败后的降级处理

---

**修改 2**: `saveFolderPath()` - 两平台都保存 bookmark

```swift
// 文件: Thread_Ver_0/Config.swift
// 函数: saveFolderPath()

private func saveFolderPath() {
    if let path = selectedFolderPath {
        Debugger.log("保存文件夹路径到UserDefaults: \(path)")
        UserDefaults.standard.set(path, forKey: folderPathKey)
        
        // ✅ iOS & macOS: 同时保存bookmark数据（移除了 #if os(iOS) 限制）
        if let bookmarkData = folderBookmarkData {
            Debugger.log("保存文件夹bookmark数据，大小: \(bookmarkData.count) 字节")
            UserDefaults.standard.set(bookmarkData, forKey: folderBookmarkKey)
        }
        
        UserDefaults.standard.synchronize()
        Debugger.success("文件夹路径已保存到UserDefaults")
        
        // 验证保存
        if let saved = UserDefaults.standard.string(forKey: folderPathKey) {
            Debugger.log("验证：从UserDefaults读取到: \(saved)")
        }
    } else {
        Debugger.log("清除UserDefaults中的文件夹路径和bookmark")
        UserDefaults.standard.removeObject(forKey: folderPathKey)
        UserDefaults.standard.removeObject(forKey: folderBookmarkKey)
        UserDefaults.standard.synchronize()
        folderBookmarkData = nil
    }
}
```

**关键变化**:
- ✅ 移除 `#if os(iOS)` 限制
- ✅ 两平台都保存 bookmark 到 UserDefaults

---

**修改 3**: `loadFolderPath()` - macOS 也从 bookmark 恢复

```swift
// 文件: Thread_Ver_0/Config.swift
// 函数: loadFolderPath()

private func loadFolderPath() {
    Debugger.log("从UserDefaults加载文件夹路径...")
    
    // ✅ iOS & macOS: 先尝试从bookmark恢复
    if let bookmarkData = UserDefaults.standard.data(forKey: folderBookmarkKey) {
        Debugger.log("发现文件夹bookmark数据，尝试恢复访问")
        do {
            var isStale = false
            
            #if os(iOS)
            let url = try URL(resolvingBookmarkData: bookmarkData, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
            #else
            // ✅ macOS: 使用 .withSecurityScope 选项
            let url = try URL(resolvingBookmarkData: bookmarkData, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
            #endif
            
            if isStale {
                Debugger.log("⚠️ 文件夹Bookmark已过期，但尝试继续使用")
            }
            
            Debugger.success("从bookmark恢复文件夹URL成功: \(url.path)")
            folderBookmarkData = bookmarkData
            selectedFolderPath = url.path
            return
        } catch {
            Debugger.error("从bookmark恢复文件夹失败: \(error.localizedDescription)")
            UserDefaults.standard.removeObject(forKey: folderBookmarkKey)
        }
    }
    
    // 如果 bookmark 不存在或恢复失败，尝试使用路径
    if let path = UserDefaults.standard.string(forKey: folderPathKey) {
        // ... (路径验证逻辑)
    }
}
```

**关键变化**:
- ✅ 移除 `#if os(iOS)` 包裹
- ✅ macOS 使用 `.withSecurityScope` 选项恢复
- ✅ 应用启动时自动恢复访问权限

---

### 3. RecordList.swift - 文件夹访问

**修改**: `checkFolderFile()` - macOS 也调用 Security-Scoped Resource API

```swift
// 文件: Thread_Ver_0/RecordList.swift
// 函数: checkFolderFile()

private func checkFolderFile() {
    Debugger.log("📁 === 开始检查文件夹中的 defaultStore1.txt ===")
    
    guard let folderPath = config.selectedFolderPath else {
        Debugger.log("📁 未选择文件夹，跳过检查")
        return
    }
    
    Debugger.log("📁 已选择文件夹: \(folderPath)")
    
    // ✅ 获取文件夹 URL（统一代码）
    guard let folderURL = config.getAccessibleFolderURL() else {
        Debugger.error("📁 无法获取文件夹URL")
        return
    }
    
    // ✅ iOS & macOS: 开始访问安全作用域资源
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
    
    // ... (文件检查逻辑)
}
```

**关键变化**:
- ✅ 移除 `#if os(iOS)` 和 `#else` 分支
- ✅ macOS 也调用 `startAccessingSecurityScopedResource()`
- ✅ 统一两平台的文件访问逻辑

---

## 📊 修改对比表

| 功能 | 修改前 (macOS) | 修改后 (macOS) |
|------|---------------|---------------|
| **选择文件夹** | ✅ `NSOpenPanel` | ✅ `NSOpenPanel` + 创建 bookmark |
| **创建 Bookmark** | ❌ 无 | ✅ `.withSecurityScope` |
| **保存 Bookmark** | ❌ 无 | ✅ 保存到 UserDefaults |
| **从 Bookmark 恢复** | ❌ 无 | ✅ `.withSecurityScope` |
| **访问资源** | ❌ 直接用路径 | ✅ `startAccessingSecurityScopedResource()` |
| **释放资源** | ❌ 无 | ✅ `stopAccessingSecurityScopedResource()` |

---

## ✅ 预期效果

### 修改前 (macOS)

```
🔍 选择的文件夹: /Users/.../testStore
✅ 文件存在: defaultStore1.txt
❌ 文件不可读（权限不足）
```

### 修改后 (macOS)

```
💻 macOS选择器返回文件夹URL: file:///.../testStore/
💻 开始创建文件夹bookmark...
✅ 文件夹Bookmark创建成功，大小: 1234 字节
💻 文件夹bookmark已保存到Config
🔍 保存文件夹路径到UserDefaults: /Users/.../testStore
🔍 保存文件夹bookmark数据，大小: 1234 字节
✅ 文件夹路径已保存到UserDefaults

📁 macOS: 文件夹安全作用域资源访问: true
✅ 文件存在: defaultStore1.txt
✅ 文件可读
🔍 文件大小: 30952 字节
```

---

## 🔍 Security-Scoped Bookmark 完整生命周期

### 1. 创建阶段

```swift
let bookmarkData = try url.bookmarkData(
    options: .withSecurityScope,  // macOS 必须
    includingResourceValuesForKeys: nil,
    relativeTo: nil
)
Config.shared.folderBookmarkData = bookmarkData
```

### 2. 持久化阶段

```swift
UserDefaults.standard.set(bookmarkData, forKey: folderBookmarkKey)
UserDefaults.standard.synchronize()
```

### 3. 恢复阶段（应用重启）

```swift
let url = try URL(
    resolvingBookmarkData: bookmarkData,
    options: .withSecurityScope,  // macOS 必须
    bookmarkDataIsStale: &isStale
)
```

### 4. 访问阶段

```swift
let didStart = url.startAccessingSecurityScopedResource()
defer {
    if didStart {
        url.stopAccessingSecurityScopedResource()
    }
}
// 进行文件操作
```

---

## 🎯 关键技术点

### 1. macOS Bookmark Options

| Option | iOS | macOS | 说明 |
|--------|-----|-------|------|
| 创建时 | `[]` 或 `.minimalBookmark` | `.withSecurityScope` | macOS 必须指定 |
| 解析时 | `[]` | `.withSecurityScope` | macOS 必须指定 |

### 2. iCloud 文件访问顺序

```
1. 创建 Security-Scoped Bookmark
2. 保存 Bookmark Data 到持久化存储
3. 从 Bookmark Data 解析 URL
4. 调用 startAccessingSecurityScopedResource()
5. 访问文件（如果是占位符，系统会自动下载）
6. 调用 stopAccessingSecurityScopedResource()
```

### 3. 沙盒限制

macOS 沙盒应用 (`com.apple.security.app-sandbox`) 需要：
- ✅ Security-Scoped Bookmark
- ✅ `com.apple.security.files.user-selected.read-write` 权限
- ✅ 正确的 startAccessing/stopAccessing 配对

---

## 🔧 测试建议

### 1. 基本功能测试

- ✅ 选择 iCloud Drive 文件夹
- ✅ 检查 bookmark 创建和保存（查看日志）
- ✅ 验证文件可读
- ✅ 应用重启后仍可访问

### 2. iCloud 占位符测试

- ✅ 选择未完全下载的文件（云朵图标）
- ✅ 访问时应自动触发下载
- ✅ 下载完成后可读取内容

### 3. 权限测试

- ✅ 沙盒应用能正确访问用户选择的文件夹
- ✅ 未选择的文件夹无法访问（沙盒限制）

---

## 📝 注意事项

### 1. 平台差异

- **iOS**: 自动管理 bookmark 权限，选项简单
- **macOS**: 必须显式指定 `.withSecurityScope`

### 2. 错误处理

- Bookmark 创建失败时降级为路径访问
- Bookmark 解析失败时清理 UserDefaults
- 资源访问失败时提示用户重新选择

### 3. 资源管理

- 始终使用 `defer` 确保 `stopAccessingSecurityScopedResource()` 被调用
- 避免资源泄漏

---

## 🎉 结论

通过此次修改，macOS 现在拥有了与 iOS 完全相同的 Security-Scoped Bookmark 机制：

1. ✅ **持久化访问权限** - 应用重启后仍可访问
2. ✅ **iCloud 文件支持** - 自动处理占位符下载
3. ✅ **沙盒兼容** - 符合 App Sandbox 要求
4. ✅ **统一实现** - iOS 和 macOS 代码高度一致

这解决了 macOS 无法读取 iCloud Drive 文件的根本问题，并为未来的跨平台开发奠定了基础。


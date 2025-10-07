# 调试指南

## 如何查看调试输出

### Xcode
1. 运行应用（Command + R）
2. 打开底部的调试控制台（Command + Shift + Y）
3. 执行操作（选择文件、填写表单、点击Confirm）
4. 在控制台中查看详细的调试日志

### 调试符号说明
- 🔍 普通日志信息
- ✅ 成功操作
- ❌ 错误信息

## 调试信息包括的内容

### 1. Config.swift - 文件路径管理
- 初始化Config
- 从UserDefaults加载文件路径
- 保存文件路径到UserDefaults
- 文件路径变化的旧值和新值
- 验证保存是否成功

### 2. RecordFormView.swift - 表单提交
- Confirm按钮点击
- 检查是否选择了文件
- 检查detail内容（原始长度和去空白后的长度）
- 创建记录（包含UUID和类型）
- 调用写入操作
- 显示成功或失败结果

### 3. Record.swift - 文件写入
- 文件路径和URL
- 记录详情（UUID、类型、detail）
- JSON字符串生成
- 目录检查和创建
- 文件存在性检查
- 读取现有内容
- 文件属性和权限
- 写入操作
- 写入后验证
- 详细的错误信息

## 常见问题排查

### 问题1: 文件写入失败
**调试步骤：**
1. 检查控制台中的"文件路径"是否正确
2. 查看"目录路径"是否存在
3. 检查"文件属性"中的权限信息
4. 查看具体的错误信息

### 问题2: 文件路径未保存
**调试步骤：**
1. 查看"保存文件路径到UserDefaults"日志
2. 检查"验证：从UserDefaults读取到"是否有输出
3. 重启应用，查看"从UserDefaults加载文件路径"日志

### 问题3: 记录未追加到文件
**调试步骤：**
1. 查看"JSON字符串生成成功"日志，确认JSON格式正确
2. 检查"现有内容字节数"，确认读取现有内容成功
3. 查看"准备写入，总字节数"，确认内容准备正确
4. 检查"文件写入成功"日志
5. 验证"验证写入后的文件字节数"是否增加

### 问题4: iOS沙盒权限问题
在iOS上，如果通过UIDocumentPicker选择的文件无法写入，可能是沙盒权限问题：
1. 确保使用了`startAccessingSecurityScopedResource()`
2. 检查是否调用了`stopAccessingSecurityScopedResource()`
3. 考虑使用`asCopy: true`将文件复制到应用的沙盒中

### 问题5: macOS文件权限
在macOS上，检查：
1. 应用是否有文件访问权限
2. 目标目录是否可写
3. 是否启用了App Sandbox（查看entitlements文件）

## 输出示例

```
🔍 [Config.swift:25] init() - 初始化Config...
🔍 [Config.swift:48] loadFilePath() - 从UserDefaults加载文件路径...
✅ [Config.swift:50] loadFilePath() - 加载到文件路径: /Users/shaun/test.txt
🔍 [RecordFormView.swift:114] handleConfirm() - === 开始处理Confirm按钮点击 ===
✅ [RecordFormView.swift:125] handleConfirm() - 文件已选择: /Users/shaun/test.txt
✅ [RecordFormView.swift:140] handleConfirm() - detail验证通过
✅ [RecordFormView.swift:146] handleConfirm() - 记录创建成功，UUID: ABC-123
🔍 [Record.swift:70] appendRecord(_:to:) - 开始追加记录到文件
🔍 [Record.swift:81] appendRecord(_:to:) - JSON字符串生成成功:
{
  "detail" : "测试内容",
  "type" : "cue",
  ...
}
✅ [Record.swift:130] appendRecord(_:to:) - 文件写入成功！
✅ [RecordFormView.swift:154] handleConfirm() - === 记录保存成功！===
```

## 建议

1. **首次运行时**：仔细查看所有日志，确保每个步骤都正常
2. **出现问题时**：复制完整的控制台输出，分析失败的具体位置
3. **macOS测试**：先在macOS上测试，因为文件权限相对简单
4. **iOS测试**：在iOS模拟器上测试时，注意沙盒路径
5. **生产环境**：可以通过修改Debugger类来控制是否输出日志

## 禁用调试日志

如果要在生产环境中禁用调试日志，修改 `Debugger.swift`：

```swift
public final class Debugger {
    static let isEnabled = false  // 改为false禁用
    
    static func log(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        guard isEnabled else { return }
        // ... 原有代码
    }
}
```



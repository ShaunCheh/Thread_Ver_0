/*
{
uuid: auto-generated
time: 20251006_212849 "%Y%m%d_%H%M%S"
type: cue/move
detail: string
preceding: uuid(optional)
}
*/
/*
Form 

 ---------------
| cue   | move  |
 ---------------
|               |
|    detail     | 
|               | 
 ---------------
   confirm  <-- button
*/

import Foundation

// MARK: - Record Model
struct Record: Codable {
    let uuid: String
    let time: String
    let type: RecordType
    let detail: String
    let preceding: String?
    
    enum RecordType: String, Codable {
        case cue = "cue"
        case move = "move"
    }
    
    init(type: RecordType, detail: String, preceding: String? = nil) {
        self.uuid = UUID().uuidString
        
        // 格式化时间为 YYYYMMdd_HHmmss (24小时制)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")  // 确保使用24小时制，不受系统设置影响
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        self.time = formatter.string(from: Date())
        
        self.type = type
        self.detail = detail
        self.preceding = preceding
    }
    
    // 转换为JSON字符串
    func toJSONString() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        
        guard let jsonData = try? encoder.encode(self),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return nil
        }
        
        return jsonString
    }
}

// MARK: - File Writer
class RecordFileWriter {
    
    /// 将记录追加到指定文件
    static func appendRecord(_ record: Record, to filePath: String) -> Result<Void, RecordError> {
        Debugger.log("开始追加记录到文件")
        Debugger.log("文件路径: \(filePath)")
        Debugger.log("记录UUID: \(record.uuid)")
        Debugger.log("记录类型: \(record.type.rawValue)")
        Debugger.log("记录详情: \(record.detail)")
        
        guard let jsonString = record.toJSONString() else {
            Debugger.error("无法将记录转换为JSON字符串")
            return .failure(.encodingFailed)
        }
        
        Debugger.log("JSON字符串生成成功:\n\(jsonString)")
        
        // iOS: 尝试从bookmark获取URL
        #if os(iOS)
        guard let fileURL = Config.shared.getAccessibleFileURL() else {
            Debugger.error("无法获取文件URL")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -3, userInfo: [NSLocalizedDescriptionKey: "无法获取文件访问权限"])))
        }
        #else
        let fileURL = URL(fileURLWithPath: filePath)
        #endif
        
        Debugger.log("文件URL: \(fileURL.absoluteString)")
        Debugger.log("文件路径: \(fileURL.path)")
        
        // iOS: 开始访问安全作用域资源
        #if os(iOS)
        let didStartAccessing = fileURL.startAccessingSecurityScopedResource()
        Debugger.log("📱 开始访问安全作用域资源: \(didStartAccessing)")
        defer {
            if didStartAccessing {
                fileURL.stopAccessingSecurityScopedResource()
                Debugger.log("📱 停止访问安全作用域资源")
            }
        }
        #endif
        
        // 检查文件是否存在
        let fileManager = Foundation.FileManager.default
        
        do {
            // 检查目录是否存在和可访问
            let directory = fileURL.deletingLastPathComponent()
            Debugger.log("目录路径: \(directory.path)")
            
            var isDirectory: ObjCBool = false
            let directoryExists = fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory)
            
            if !directoryExists {
                Debugger.log("目录不存在，尝试创建目录")
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
                Debugger.success("目录创建成功")
            } else if !isDirectory.boolValue {
                Debugger.error("路径存在但不是目录")
                return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -1, userInfo: [NSLocalizedDescriptionKey: "路径不是有效的目录"])))
            } else {
                Debugger.log("目录已存在")
            }
            
            // 读取现有内容（如果文件存在）
            var content = ""
            if fileManager.fileExists(atPath: fileURL.path) {
                Debugger.log("文件已存在，读取现有内容")
                content = try String(contentsOf: fileURL, encoding: .utf8)
                Debugger.log("现有内容字节数: \(content.count)")
                // 如果文件不为空，添加换行符
                if !content.isEmpty && !content.hasSuffix("\n") {
                    content += "\n"
                    Debugger.log("添加换行符")
                }
            } else {
                Debugger.log("文件不存在，将创建新文件")
            }
            
            // 追加新记录
            content += jsonString + "\n"
            Debugger.log("准备写入，总字节数: \(content.count)")
            
            // 检查文件属性（仅用于调试）
            if fileManager.fileExists(atPath: fileURL.path) {
                do {
                    let attributes = try fileManager.attributesOfItem(atPath: fileURL.path)
                    Debugger.log("文件属性: \(attributes)")
                } catch {
                    Debugger.log("无法获取文件属性: \(error.localizedDescription)")
                }
            }
            
            // 写入文件
            Debugger.log("开始写入文件...")
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            Debugger.success("文件写入成功！")
            
            // 验证写入
            let verifyContent = try String(contentsOf: fileURL, encoding: .utf8)
            Debugger.log("验证写入后的文件字节数: \(verifyContent.count)")
            
            return .success(())
        } catch {
            Debugger.error("写入文件失败: \(error.localizedDescription)")
            Debugger.error("错误详情: \(error)")
            return .failure(.writeFailed(error))
        }
    }
    
    enum RecordError: LocalizedError {
        case encodingFailed
        case writeFailed(Error)
        
        var errorDescription: String? {
            switch self {
            case .encodingFailed:
                return "无法编码记录为JSON格式"
            case .writeFailed(let error):
                return "写入文件失败: \(error.localizedDescription)"
            }
        }
    }
}
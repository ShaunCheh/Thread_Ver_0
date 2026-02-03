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

// MARK: - Attachment Model (方案C：结构化附件 + 兼容旧 JSON)

enum AttachmentKind: String, Codable {
    case image
    case video
}

/// 结构化附件引用
/// - Purpose: 用于替代旧的 attachments:[String]（仅图片ID），支持图片/视频，并保留文件扩展名
struct AttachmentRef: Codable, Hashable, Identifiable {
    let kind: AttachmentKind
    let id: String
    /// 文件扩展名（不含点）：图片通常是 "png"，视频常见 "mov"/"mp4"
    let ext: String

    /// 调试/日志用：稳定字符串 key（不影响 Identifiable.id 的语义）
    var debugKey: String { "\(kind.rawValue):\(id).\(ext)" }

    static func image(id: String, ext: String = "png") -> AttachmentRef {
        AttachmentRef(kind: .image, id: id, ext: ext)
    }

    static func video(id: String, ext: String) -> AttachmentRef {
        AttachmentRef(kind: .video, id: id, ext: ext)
    }
}

// MARK: - Record Model
struct Record: Codable, Identifiable {
    let uuid: String
    let time: String
    let type: RecordType
    let detail: String
    let preceding: String?
    let attachments: [AttachmentRef]?  // 结构化附件（图片/视频）
    let threadRefs: [String]?   // 关联的 Thread UUID 列表，可为空

    /// 兼容旧 JSON：历史 `defaultStore1.txt` 中 attachments 是 `[String]`（图片ID数组）
    /// - 仅用于在编码时保留旧形态（避免“读旧 -> 写新”把历史记录全部迁移）
    private let legacyImageAttachmentIDs: [String]?
    
    var id: String { uuid }
    
    enum RecordType: String, Codable {
        case cue = "cue"
        case move = "move"
    }

    private enum CodingKeys: String, CodingKey {
        case uuid, time, type, detail, preceding, attachments, threadRefs
    }

    /// 仅供内部：判断当前 attachments 是否等价于 legacy 图片列表
    private static func isEquivalentToLegacyImages(_ attachments: [AttachmentRef], legacyIDs: [String]) -> Bool {
        guard attachments.count == legacyIDs.count else { return false }
        for (a, id) in zip(attachments, legacyIDs) {
            if a.kind != .image { return false }
            if a.id != id { return false }
            if a.ext.lowercased() != "png" { return false }
        }
        return true
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        uuid = try c.decode(String.self, forKey: .uuid)
        time = try c.decode(String.self, forKey: .time)
        type = try c.decode(RecordType.self, forKey: .type)
        detail = try c.decode(String.self, forKey: .detail)
        preceding = try c.decodeIfPresent(String.self, forKey: .preceding)
        threadRefs = try c.decodeIfPresent([String].self, forKey: .threadRefs)

        // attachments: 支持两种形态
        // - 新：[{kind,id,ext}, ...]
        // - 旧：["20251107_234502", ...] （默认视为 png 图片）
        if let refs = try? c.decodeIfPresent([AttachmentRef].self, forKey: .attachments) {
            attachments = refs
            legacyImageAttachmentIDs = nil
        } else if let legacy = try? c.decodeIfPresent([String].self, forKey: .attachments) {
            legacyImageAttachmentIDs = legacy
            attachments = legacy.map { AttachmentRef.image(id: $0, ext: "png") }
        } else {
            attachments = nil
            legacyImageAttachmentIDs = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(uuid, forKey: .uuid)
        try c.encode(time, forKey: .time)
        try c.encode(type, forKey: .type)
        try c.encode(detail, forKey: .detail)
        try c.encodeIfPresent(preceding, forKey: .preceding)
        try c.encodeIfPresent(threadRefs, forKey: .threadRefs)

        // 编码策略：
        // - 若该 Record 来自旧 JSON（legacyImageAttachmentIDs 非空），且当前 attachments 仍等价于 legacy 图片列表，
        //   则继续写旧形态（[String]），保证“旧记录按旧格式存，新记录用新格式”。\n
        // - 其他情况（包括含视频/编辑重写/新建记录）写新形态（[AttachmentRef]）。\n
        if let legacyIDs = legacyImageAttachmentIDs,
           let atts = attachments,
           Self.isEquivalentToLegacyImages(atts, legacyIDs: legacyIDs) {
            try c.encode(legacyIDs, forKey: .attachments)
        } else {
            try c.encodeIfPresent(attachments, forKey: .attachments)
        }
    }

    /// 兼容旧调用方：仅图片的 id 列表（用于旧 UI/旧 EventList 蓝圈逻辑）
    var imageAttachmentIDs: [String] {
        (attachments ?? []).compactMap { $0.kind == .image ? $0.id : nil }
    }
    
    init(type: RecordType, detail: String, preceding: String? = nil, attachments: [AttachmentRef]? = nil, threadRefs: [String]? = nil) {
        self.uuid = UUID().uuidString
        
        // 格式化时间为 YYYYMMdd_HHmmss (24小时制)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")  // 确保使用24小时制，不受系统设置影响
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        self.time = formatter.string(from: Date())
        
        self.type = type
        self.detail = detail
        self.preceding = preceding
        self.attachments = attachments
        self.threadRefs = threadRefs
        self.legacyImageAttachmentIDs = nil
    }
    
    /// 使用自定义时间创建记录
    init(type: RecordType, detail: String, customDate: Date, preceding: String? = nil, attachments: [AttachmentRef]? = nil, threadRefs: [String]? = nil) {
        self.uuid = UUID().uuidString
        
        // 格式化自定义时间为 YYYYMMdd_HHmmss (24小时制)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        self.time = formatter.string(from: customDate)
        
        self.type = type
        self.detail = detail
        self.preceding = preceding
        self.attachments = attachments
        self.threadRefs = threadRefs
        self.legacyImageAttachmentIDs = nil
    }
    
    /// 使用既有 uuid/time 初始化记录（编辑场景）
    init(uuid: String, time: String, type: RecordType, detail: String, preceding: String? = nil, attachments: [AttachmentRef]? = nil, threadRefs: [String]? = nil) {
        self.uuid = uuid
        self.time = time
        self.type = type
        self.detail = detail
        self.preceding = preceding
        self.attachments = attachments
        self.threadRefs = threadRefs
        self.legacyImageAttachmentIDs = nil
    }
    
    /// 转换为JSON字符串，末尾添加;分隔符
    func toJSONString() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        
        guard let jsonData = try? encoder.encode(self),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return nil
        }
        
        // 在JSON对象末尾添加分号作为分隔符
        return jsonString + ";"
    }
}

// MARK: - Edge Model
/// Edge 表示两个 Record 之间的一条“连接”或“关系”。
/// 用途：在连线结束命中另一行绿色圆圈时，可创建一条 Edge 记录该连接。
/// 设计说明：
/// - 仅存储两端的 Record uuid，避免复制整个 Record 内容，保持轻量与去重能力。
/// - 提供创建时间戳便于调试与后续排序。
/// - Identifiable 便于在 SwiftUI 中使用；id 使用 UUID 生成确保唯一。
/// - Codable/Hashable 便于序列化与集合操作（去重、查找）。
struct Edge: Codable, Hashable, Identifiable {
    /// 唯一标识（与业务无关，仅用于UI / 集合操作）
    let id: String
    /// 源节点 Record 的 uuid（发起连线的行）
    let sourceUUID: String
    /// 目标节点 Record 的 uuid（连线命中的行）
    let targetUUID: String
    /// 创建时间，格式 yyyyMMdd_HHmmss，便于日志对齐
    let createdAt: String
    
    /// 初始化：使用两个 Record 生成 Edge
    init(source: Record, target: Record, date: Date = Date()) {
        self.id = UUID().uuidString
        self.sourceUUID = source.uuid
        self.targetUUID = target.uuid
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        self.createdAt = formatter.string(from: date)
    }
    
    /// 便捷：转为单行 JSON 字符串（不带分号）用于日志
    func toJSONString() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - File Writer
class RecordFileWriter {
    
    /// 保存图片到选定文件夹下的 img 子目录
    /// - Parameters:
    ///   - imageData: 图片数据
    ///   - timestamp: 时间戳（格式：yyyyMMdd_HHmmss）
    /// - Returns: 成功返回图片ID（时间戳），失败返回错误
    static func saveImage(_ imageData: Data, timestamp: String) -> Result<String, RecordError> {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("🖼️ 无法获取文件夹URL")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -20, userInfo: [NSLocalizedDescriptionKey: "无法获取文件夹访问权限"])))
        }
        
        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        
        // 创建 img 文件夹
        let imgFolderURL = folderURL.appendingPathComponent("img")
        let fileManager = FileManager.default
        
        do {
            let imgFolderExists = fileManager.fileExists(atPath: imgFolderURL.path)
            Debugger.log("🖼️ 检测 img 文件夹存在性: \(imgFolderExists ? "已存在" : "不存在")")
            
            if !imgFolderExists {
                Debugger.log("🖼️ 开始创建 img 文件夹...")
                try fileManager.createDirectory(at: imgFolderURL, withIntermediateDirectories: true, attributes: nil)
                Debugger.success("🖼️ img 文件夹创建成功")
            }
            
            // 保存图片文件（使用 .png 扩展名）
            let imageFileURL = imgFolderURL.appendingPathComponent("\(timestamp).png")
            try imageData.write(to: imageFileURL)
            Debugger.success("🖼️ 图片保存成功: \(timestamp).png")
            
            return .success(timestamp)
        } catch {
            Debugger.error("🖼️ 保存图片失败: \(error.localizedDescription)")
            return .failure(.writeFailed(error))
        }
    }

    /// 保存视频到选定文件夹下的 vid 子目录（仅复制，不生成缩略图）
    /// - Parameters:
    ///   - sourceURL: PHPicker 提供的临时视频文件 URL
    ///   - timestamp: 作为视频ID与文件名（yyyyMMdd_HHmmss）
    /// - Returns: 成功返回结构化附件引用（kind=.video），失败返回错误
    static func saveVideo(from sourceURL: URL, timestamp: String) -> Result<AttachmentRef, RecordError> {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("🎞️ 无法获取文件夹URL")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -21, userInfo: [NSLocalizedDescriptionKey: "无法获取文件夹访问权限"])))
        }

        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }

        let fm = FileManager.default
        let vidFolderURL = folderURL.appendingPathComponent("vid")
        let extRaw = sourceURL.pathExtension
        let ext = extRaw.isEmpty ? "mov" : extRaw.lowercased()
        let destURL = vidFolderURL.appendingPathComponent("\(timestamp).\(ext)")

        do {
            if !fm.fileExists(atPath: vidFolderURL.path) {
                try fm.createDirectory(at: vidFolderURL, withIntermediateDirectories: true, attributes: nil)
                Debugger.success("🎞️ vid 文件夹创建成功")
            }

            // 若目标已存在，先删除（容错）
            if fm.fileExists(atPath: destURL.path) {
                try fm.removeItem(at: destURL)
            }

            try fm.copyItem(at: sourceURL, to: destURL)
            Debugger.success("🎞️ 视频保存成功: \(destURL.lastPathComponent)")
            return .success(.video(id: timestamp, ext: ext))
        } catch {
            Debugger.error("🎞️ 保存视频失败: \(error.localizedDescription)")
            return .failure(.writeFailed(error))
        }
    }

    /// 删除视频原件（vid/<id>.<ext>）
    static func deleteVideo(id: String, ext: String) -> Result<Void, RecordError> {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("🎞️ 无法获取文件夹URL")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -22, userInfo: [NSLocalizedDescriptionKey: "无法获取文件夹访问权限"])))
        }

        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }

        let fm = FileManager.default
        let url = folderURL.appendingPathComponent("vid/\(id).\(ext)")
        do {
            if fm.fileExists(atPath: url.path) {
                try fm.removeItem(at: url)
            }
            Debugger.success("🎞️ 视频删除成功: \(url.lastPathComponent)")
            return .success(())
        } catch {
            Debugger.error("🎞️ 删除视频失败: \(error.localizedDescription)")
            return .failure(.writeFailed(error))
        }
    }
    
    /// 将记录追加到指定文件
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
    
    /// 追加记录到已选择文件夹中的 defaultStore1.txt（JSON数组格式）
    /// - Note: 原先为私有，现公开以允许在未选择具体文件时直接写入文件夹默认存储。
    static func appendRecordToFolderStore(_ record: Record) -> Result<Void, RecordError> {
        guard let folderPath = Config.shared.selectedFolderPath else {
            Debugger.error("📁 未选择文件夹，跳过写入 defaultStore1.txt")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -10, userInfo: [NSLocalizedDescriptionKey: "未选择文件夹"])))
        }
        
        Debugger.log("📁 文件夹路径: \(folderPath)")
        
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
            
            // Widget 同步（方案A）：更新“当前周7天热力图（cue/move）”到 App Group，供 Widget 绘制
            // File: Thread_Ver_0/Record.swift
            // Function: RecordFileWriter.appendRecordToFolderStore(_:)
            WidgetHeatmapWeekStore.syncCurrentWeekToAppGroup(records: records)
            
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
    
    /// 更新已存在的记录（根据 uuid 替换）
    static func updateRecordInFolderStore(_ updatedRecord: Record) -> Result<Void, RecordError> {
        guard let folderPath = Config.shared.selectedFolderPath else {
            Debugger.error("📁 未选择文件夹，无法更新 defaultStore1.txt")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -30, userInfo: [NSLocalizedDescriptionKey: "未选择文件夹"])))
        }
        
        Debugger.log("📁 [更新] 文件夹路径: \(folderPath)")
        
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("📁 无法获取文件夹URL")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -31, userInfo: [NSLocalizedDescriptionKey: "无法获取文件夹访问权限"])))
        }
        
        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                folderURL.stopAccessingSecurityScopedResource()
                Debugger.log("📁 停止文件夹安全作用域资源访问")
            }
        }
        
        let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
        let fileManager = Foundation.FileManager.default
        
        do {
            guard fileManager.fileExists(atPath: fileURL.path) else {
                Debugger.error("📁 [更新] 文件不存在: \(fileURL.path)")
                return .failure(.recordNotFound)
            }
            
            let content = try String(contentsOf: fileURL, encoding: .utf8)
            guard let data = content.data(using: .utf8) else {
                Debugger.error("📁 [更新] 无法将文件内容转换为 Data")
                return .failure(.encodingFailed)
            }
            
            var records = try JSONDecoder().decode([Record].self, from: data)
            guard let index = records.firstIndex(where: { $0.uuid == updatedRecord.uuid }) else {
                Debugger.error("📁 [更新] 未找到匹配记录 uuid=\(updatedRecord.uuid)")
                return .failure(.recordNotFound)
            }
            
            records[index] = updatedRecord
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let jsonData = try encoder.encode(records)
            guard let jsonString = String(data: jsonData, encoding: .utf8) else {
                Debugger.error("📁 [更新] 无法转换编码后的数据为字符串")
                return .failure(.encodingFailed)
            }
            
            try jsonString.write(to: fileURL, atomically: true, encoding: .utf8)
            Debugger.success("📁 [更新] 记录更新成功")
            
            // Widget 同步（方案A）：更新“当前周7天热力图（cue/move）”到 App Group，供 Widget 绘制
            // File: Thread_Ver_0/Record.swift
            // Function: RecordFileWriter.updateRecordInFolderStore(_:)
            WidgetHeatmapWeekStore.syncCurrentWeekToAppGroup(records: records)
            
            return .success(())
        } catch let error as DecodingError {
            Debugger.error("📁 [更新] 解码失败: \(error.localizedDescription)")
            return .failure(.readFailed(error))
        } catch {
            Debugger.error("📁 [更新] 写入失败: \(error.localizedDescription)")
            return .failure(.writeFailed(error))
        }
    }
    
    static func appendRecord(_ record: Record, to filePath: String) -> Result<Void, RecordError> {
        Debugger.log("开始追加记录到文件（JSON数组格式）")
        Debugger.log("文件路径: \(filePath)")
        Debugger.log("记录UUID: \(record.uuid)")
        Debugger.log("记录类型: \(record.type.rawValue)")
        Debugger.log("记录详情: \(record.detail)")
        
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
            Debugger.log("开始写入JSON数组...")
            try jsonString.write(to: fileURL, atomically: true, encoding: .utf8)
            Debugger.success("JSON数组写入成功！")
            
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

    /// 列出所有可能的存储位置（调试用）
    static func listAllStorageLocations() {
        #if os(iOS)
        let fileManager = FileManager.default
        
        Debugger.log("=== 所有存储位置对比 ===")
        
        // 位置 1：iCloud Container（当前使用 - 用户不可见）
        if let iCloudURL = fileManager.url(forUbiquityContainerIdentifier: nil) {
            let iCloudFile = iCloudURL.appendingPathComponent("Documents/defaultThread.txt")
            let exists = fileManager.fileExists(atPath: iCloudFile.path)
            Debugger.log("📦 iCloud Container（隐藏位置）:")
            Debugger.log("   路径: \(iCloudFile.path)")
            Debugger.log("   文件存在: \(exists ? "✅ 是" : "❌ 否")")
            if exists {
                if let size = try? fileManager.attributesOfItem(atPath: iCloudFile.path)[.size] as? Int {
                    Debugger.log("   文件大小: \(size) 字节")
                }
            }
        } else {
            Debugger.log("❌ 无法访问 iCloud Container")
        }
        
        // 位置 2：本地 Documents（"我的 iPhone" - 需要 File Sharing）
        let localDocs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let localFile = localDocs.appendingPathComponent("defaultThread.txt")
        let localExists = fileManager.fileExists(atPath: localFile.path)
        Debugger.log("📱 本地 Documents（'我的 iPhone'）:")
        Debugger.log("   路径: \(localFile.path)")
        Debugger.log("   文件存在: \(localExists ? "✅ 是" : "❌ 否")")
        if localExists {
            if let size = try? fileManager.attributesOfItem(atPath: localFile.path)[.size] as? Int {
                Debugger.log("   文件大小: \(size) 字节")
            }
        }
        Debugger.log("   用户可见: \(localExists ? "需要启用 File Sharing" : "需要写入文件 + 启用 File Sharing")")
        
        Debugger.log("======================")
        #endif
    }
    
    static func testiOSDefaultWrite(_ record: Record) -> Result<Void, RecordError> {
        #if os(iOS)
        Debugger.log("开始测试iOS默认路径写入")
        
        // 先显示所有存储位置
        listAllStorageLocations()
        
        guard let jsonString = record.toJSONString() else {
            Debugger.error("无法将记录转换为JSON字符串")
            return .failure(.encodingFailed)
        }
        
        // 使用 iCloud 容器路径（唯一被 iOS 允许的方式）
        let fileManager = FileManager.default
        guard let iCloudURL = fileManager.url(forUbiquityContainerIdentifier: nil) else {
            Debugger.error("无法获取iCloud容器URL")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -2, userInfo: [NSLocalizedDescriptionKey: "无法获取iCloud容器URL"])))
        }
        
        // 使用 Documents 文件夹（iCloud Container 内部）
        let fileURL = iCloudURL.appendingPathComponent("Documents/defaultThread.txt")
        let didStartAccessing = fileURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }


        do {
            let directory = fileURL.deletingLastPathComponent()
            Debugger.log("目录路径: \(directory.path)")
            var isDirectory: ObjCBool = false
            let directoryExists = fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory)
            if !directoryExists {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
                Debugger.success("目录创建成功")
            } else if !isDirectory.boolValue {
                Debugger.error("路径存在但不是目录")
                return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -1, userInfo: [NSLocalizedDescriptionKey: "路径不是有效的目录"])))
            } else {
                Debugger.log("目录已存在")
            }

            var content = ""
            if fileManager.fileExists(atPath: fileURL.path) {
                Debugger.log("文件已存在，读取现有内容")
                content = try String(contentsOf: fileURL, encoding: .utf8)
                Debugger.log("现有内容字节数: \(content.count)")
            } else {
                Debugger.log("文件不存在，将创建新文件")
            }
            content += jsonString + "\n"
            Debugger.log("准备写入，总字节数: \(content.count)")
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            Debugger.success("文件写入成功！")
            let verifyContent = try String(contentsOf: fileURL, encoding: .utf8)
            Debugger.log("验证写入后的文件字节数: \(verifyContent.count)")
            return .success(())
        } catch {
            Debugger.error("写入文件失败: \(error.localizedDescription)")
            Debugger.error("错误详情: \(error)")
            return .failure(.writeFailed(error))
        }

        // return appendRecord(record, to: testiOSDefaultPath)
        #else
        return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -4, userInfo: [NSLocalizedDescriptionKey: "只能在iOS上测试"])))
        #endif
    }

    static func testiOSiCloudWriteToNonRootFolder(_ record: Record) -> Result<Void, RecordError> {
        #if os(iOS)
        Debugger.log("开始测试iOS iCloud写入到非根文件夹")
        let fileManager = FileManager.default
        guard let iCloudURL = fileManager.url(forUbiquityContainerIdentifier: nil) else {
            Debugger.error("无法获取iCloud容器URL")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -2, userInfo: [NSLocalizedDescriptionKey: "无法获取iCloud容器URL"])))
        }
        let fileURL = iCloudURL.appendingPathComponent("Documents/Thread_Ver_0/defaultThread.txt")
        Debugger.log("目标路径: \(fileURL.path)")
        // TODO: 实现实际的写入逻辑
        return .success(())
        #else
        return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -4, userInfo: [NSLocalizedDescriptionKey: "只能在iOS上测试"])))
        #endif
    }
    
    /// 写入到本地 Documents（"我的 iPhone" 可见，需要启用 File Sharing）
    static func writeToLocalDocuments(_ record: Record) -> Result<Void, RecordError> {
        #if os(iOS)
        Debugger.log("开始写入到本地 Documents（'我的 iPhone'）")
        
        guard let jsonString = record.toJSONString() else {
            Debugger.error("无法将记录转换为JSON字符串")
            return .failure(.encodingFailed)
        }
        
        let fileManager = FileManager.default
        
        // 获取本地 Documents 目录
        guard let localDocs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            Debugger.error("无法获取本地 Documents 目录")
            return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -6, userInfo: [NSLocalizedDescriptionKey: "无法获取本地 Documents 目录"])))
        }
        
        let fileURL = localDocs.appendingPathComponent("defaultThread.txt")
        
        Debugger.log("目标路径: \(fileURL.path)")
        Debugger.log("提示: 此文件需要在 Info.plist 中启用 UIFileSharingEnabled 才能在'文件'App中可见")
        
        do {
            // 读取现有内容（如果文件存在）
            var content = ""
            if fileManager.fileExists(atPath: fileURL.path) {
                Debugger.log("文件已存在，读取现有内容")
                content = try String(contentsOf: fileURL, encoding: .utf8)
                Debugger.log("现有内容字节数: \(content.count)")
            } else {
                Debugger.log("文件不存在，将创建新文件")
            }
            
            // 追加新记录
            content += jsonString + "\n"
            Debugger.log("准备写入，总字节数: \(content.count)")
            
            // 写入文件
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            Debugger.success("✅ 文件写入成功！")
            Debugger.success("✅ 文件位置: \(fileURL.path)")
            Debugger.success("✅ 在'文件'App中查看: 浏览 → 我的 iPhone → Thread_Ver_0")
            
            // 验证写入
            let verifyContent = try String(contentsOf: fileURL, encoding: .utf8)
            Debugger.log("验证写入后的文件字节数: \(verifyContent.count)")
            
            return .success(())
        } catch {
            Debugger.error("写入文件失败: \(error.localizedDescription)")
            Debugger.error("错误详情: \(error)")
            return .failure(.writeFailed(error))
        }
        #else
        return .failure(.writeFailed(NSError(domain: "RecordFileWriter", code: -4, userInfo: [NSLocalizedDescriptionKey: "只能在iOS上使用"])))
        #endif
    }
    
    enum RecordError: LocalizedError {
        case encodingFailed
        case writeFailed(Error)
        case readFailed(Error)
        case recordNotFound
        
        var errorDescription: String? {
            switch self {
            case .encodingFailed:
                return "无法编码记录为JSON格式"
            case .writeFailed(let error):
                return "写入文件失败: \(error.localizedDescription)"
            case .readFailed(let error):
                return "读取文件失败: \(error.localizedDescription)"
            case .recordNotFound:
                return "未找到需要更新的记录"
            }
        }
    }
}


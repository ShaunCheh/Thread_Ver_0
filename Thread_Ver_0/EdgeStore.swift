//
//  EdgeStore.swift
//  Thread_Ver_0
//
//  Created by Codex on 2025/11/12.
//

import Foundation

/// Edge 文件写入器
/// 作用：将 Edge（两条 Record 之间的连接）以 JSON 数组的形式，
///       追加写入到用户通过 selectFolder() 选择的文件夹下的 edgeStore1.txt
class EdgeFileWriter {
    
    enum EdgeError: LocalizedError {
        case encodingFailed
        case writeFailed(Error)
        case noFolderSelected
        case noFolderURL
        
        var errorDescription: String? {
            switch self {
            case .encodingFailed: return "无法编码 Edge 为 JSON"
            case .writeFailed(let e): return "写入 edgeStore1.txt 失败: \(e.localizedDescription)"
            case .noFolderSelected: return "未选择文件夹"
            case .noFolderURL: return "无法获取文件夹访问URL"
            }
        }
    }
    
    /// 将一条 Edge 追加写入到选中文件夹下的 edgeStore1.txt（JSON 数组）
    /// - Parameter edge: 要写入的边
    /// - Returns: 写入结果
    @discardableResult
    static func appendEdgeToFolderStore(_ edge: Edge) -> Result<Void, EdgeError> {
        guard let _ = Config.shared.selectedFolderPath else {
            Debugger.error("📁 未选择文件夹，跳过写入 edgeStore1.txt")
            return .failure(.noFolderSelected)
        }
        
        // 获取文件夹 URL
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("📁 无法获取文件夹URL（edgeStore1.txt）")
            return .failure(.noFolderURL)
        }
        Debugger.log("📁 Edge 目标文件夹URL: \(folderURL.path)")
        
        // 开始访问安全作用域
        let didStart = folderURL.startAccessingSecurityScopedResource()
        #if os(iOS)
        Debugger.log("📁 iOS: 文件夹安全作用域访问(edge): \(didStart)")
        #else
        Debugger.log("📁 macOS: 文件夹安全作用域访问(edge): \(didStart)")
        #endif
        defer {
            if didStart { folderURL.stopAccessingSecurityScopedResource() }
        }
        
        // 目标文件
        let fileURL = folderURL.appendingPathComponent("edgeStore1.txt")
        Debugger.log("📁 Edge 文件: \(fileURL.path)")
        
        let fm = FileManager.default
        do {
            // 读取现有 Edge 数组
            var edges: [Edge] = []
            if fm.fileExists(atPath: fileURL.path) {
                let content = try String(contentsOf: fileURL, encoding: .utf8)
                if let data = content.data(using: .utf8), !content.isEmpty {
                    let decoder = JSONDecoder()
                    edges = try decoder.decode([Edge].self, from: data)
                    Debugger.log("📁 现有 Edge 数量: \(edges.count)")
                }
            } else {
                Debugger.log("📁 edgeStore1.txt 不存在，将创建新文件")
            }
            
            // 追加并编码
            edges.append(edge)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(edges)
            guard let json = String(data: data, encoding: .utf8) else {
                return .failure(.encodingFailed)
            }
            
            try json.write(to: fileURL, atomically: true, encoding: .utf8)
            Debugger.success("💾 ✅ Edge 写入 edgeStore1.txt 成功 (共 \(edges.count))")
            return .success(())
        } catch {
            Debugger.error("💾 Edge 写入失败: \(error.localizedDescription)")
            Debugger.error("💾 错误详情: \(error)")
            return .failure(.writeFailed(error))
        }
    }
}


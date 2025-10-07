//
//  RecordList.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/7.
//

import SwiftUI

/// RecordList - 从文件加载并显示Record列表
struct RecordList: View {
    @ObservedObject var config = Config.shared
    
    @State private var records: [Record] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    var body: some View {
        VStack(spacing: 12) {
            // 标题和刷新按钮
            HStack {
                Text("记录列表")
                    .font(.title)
                    .fontWeight(.bold)
                
                Spacer()
                
                Button(action: loadRecords) {
                    Label(isLoading ? "加载中..." : "刷新", systemImage: "arrow.clockwise")
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .disabled(isLoading)
            }
            .padding(.horizontal)
            .padding(.top)
            
            // 文件路径信息
            if let filePath = config.selectedFilePath {
                Text("文件: \(URL(fileURLWithPath: filePath).lastPathComponent)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
            }
            
            // 内容区域
            if isLoading {
                Spacer()
                ProgressView("加载中...")
                Spacer()
            } else if let error = errorMessage {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 40))
                        .foregroundColor(.orange)
                    Text("加载失败")
                        .font(.headline)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                Spacer()
            } else if records.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "tray")
                        .font(.system(size: 40))
                        .foregroundColor(.gray)
                    Text("暂无记录")
                        .font(.headline)
                }
                .padding()
                Spacer()
            } else {
                // 显示EventList
                #if os(iOS)
                EventList(records: records, scrollMultiplier: 1.0)  // iOS: 触摸手势，1:1 响应
                #elseif os(macOS)
                EventList(records: records, scrollMultiplier: 10.0) // macOS: 触摸板/滚轮，10倍放大
                #endif
            }
        }
        .onAppear {
            Debugger.log("📋 RecordList视图出现")
            if let filePath = config.selectedFilePath {
                Debugger.log("📋 检测到已选择文件: \(filePath)")
                loadRecords()
            } else {
                Debugger.log("📋 未选择文件，不加载记录")
            }
        }
    }
    
    /// 从文件加载记录
    private func loadRecords() {
        Debugger.log("📋 === 开始加载记录列表 ===")
        
        guard let filePath = config.selectedFilePath else {
            Debugger.error("📋 未选择文件")
            errorMessage = "未选择文件"
            return
        }
        
        Debugger.log("📋 文件路径: \(filePath)")
        
        isLoading = true
        errorMessage = nil
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                // iOS: 使用bookmark获取URL
                #if os(iOS)
                Debugger.log("📋 iOS: 尝试从bookmark获取URL")
                guard let fileURL = Config.shared.getAccessibleFileURL() else {
                    Debugger.error("📋 无法从bookmark获取文件URL")
                    DispatchQueue.main.async {
                        self.errorMessage = "无法获取文件访问权限"
                        self.isLoading = false
                    }
                    return
                }
                
                Debugger.log("📋 iOS: 文件URL: \(fileURL.path)")
                
                let didStartAccessing = fileURL.startAccessingSecurityScopedResource()
                Debugger.log("📋 iOS: 安全作用域资源访问: \(didStartAccessing)")
                defer {
                    if didStartAccessing {
                        fileURL.stopAccessingSecurityScopedResource()
                        Debugger.log("📋 iOS: 停止安全作用域资源访问")
                    }
                }
                #else
                let fileURL = URL(fileURLWithPath: filePath)
                Debugger.log("📋 macOS: 文件URL: \(fileURL.path)")
                #endif
                
                // 检查文件是否存在
                let fileManager = Foundation.FileManager.default
                if !fileManager.fileExists(atPath: fileURL.path) {
                    Debugger.error("📋 文件不存在: \(fileURL.path)")
                    throw NSError(domain: "RecordList", code: -1, userInfo: [NSLocalizedDescriptionKey: "文件不存在"])
                }
                
                Debugger.log("📋 文件存在，开始读取")
                
                // 读取文件内容
                let content = try String(contentsOf: fileURL, encoding: .utf8)
                Debugger.log("📋 文件内容字节数: \(content.count)")
                Debugger.log("📋 文件内容前100字符: \(String(content.prefix(100)))")
                
                // 按分号分割JSON记录（每个Record对象末尾有;分隔符）
                let jsonObjects = content.components(separatedBy: ";")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                
                Debugger.log("📋 找到 \(jsonObjects.count) 个JSON对象（按;分割）")
                
                var loadedRecords: [Record] = []
                
                for (index, jsonString) in jsonObjects.enumerated() {
                    Debugger.log("📋 处理第 \(index + 1) 个JSON对象，长度: \(jsonString.count)")
                    Debugger.log("📋 JSON对象前50字符: \(String(jsonString.prefix(50)))")
                    
                    guard let data = jsonString.data(using: .utf8) else {
                        Debugger.error("📋 第 \(index + 1) 个JSON无法转换为Data")
                        continue
                    }
                    
                    do {
                        let record = try JSONDecoder().decode(Record.self, from: data)
                        loadedRecords.append(record)
                        Debugger.success("📋 第 \(index + 1) 个JSON解析成功: \(record.detail.prefix(20))...")
                    } catch {
                        Debugger.error("📋 第 \(index + 1) 个JSON解析失败: \(error.localizedDescription)")
                        Debugger.log("📋 失败的JSON内容（前100字符）: \(String(jsonString.prefix(100)))")
                    }
                }
                
                Debugger.success("📋 总共解析成功 \(loadedRecords.count) 条记录")
                
                DispatchQueue.main.async {
                    self.records = loadedRecords
                    self.isLoading = false
                    Debugger.success("📋 === 记录列表加载完成，共 \(loadedRecords.count) 条 ===")
                }
                
            } catch {
                Debugger.error("📋 加载记录失败: \(error.localizedDescription)")
                Debugger.error("📋 错误详情: \(error)")
                DispatchQueue.main.async {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }
}

#Preview {
    RecordList()
}
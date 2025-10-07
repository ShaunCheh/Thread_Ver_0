//
//  FileViewerView.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/6.
//

import SwiftUI

struct FileViewerView: View {
    @ObservedObject var config = Config.shared
    @State private var fileContent: String = ""
    @State private var recordCount: Int = 0
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    var body: some View {
        VStack(spacing: 20) {
            Text("文件内容查看器")
                .font(.title)
                .fontWeight(.bold)
            
            if let filePath = config.selectedFilePath {
                VStack(alignment: .leading, spacing: 10) {
                    Text("文件路径:")
                        .font(.headline)
                    
                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(filePath)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                    .frame(maxHeight: 60)
                    
                    HStack {
                        Text("记录数: \(recordCount)")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        Text("字节数: \(fileContent.count)")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    
                    Button(action: loadFileContent) {
                        Label(isLoading ? "刷新中..." : "刷新内容", systemImage: "arrow.clockwise")
                            .font(.subheadline)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
                }
                .padding()
                
                // 文件内容显示
                if let error = errorMessage {
                    VStack {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 50))
                            .foregroundColor(.orange)
                        Text("读取失败")
                            .font(.headline)
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else if fileContent.isEmpty && !isLoading {
                    VStack {
                        Image(systemName: "doc.text")
                            .font(.system(size: 50))
                            .foregroundColor(.gray)
                        Text("文件为空")
                            .font(.headline)
                        Text("还没有任何记录")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                } else {
                    ScrollView {
                        Text(fileContent)
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                    .padding(.horizontal)
                }
                
            } else {
                VStack(spacing: 15) {
                    Image(systemName: "doc.questionmark")
                        .font(.system(size: 50))
                        .foregroundColor(.gray)
                    Text("未选择文件")
                        .font(.headline)
                    Text("请先在「文件」标签页选择文件")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
            }
            
            Spacer()
        }
        .padding()
        .onAppear {
            if config.selectedFilePath != nil {
                loadFileContent()
            }
        }
    }
    
    private func loadFileContent() {
        guard let filePath = config.selectedFilePath else { return }
        
        isLoading = true
        errorMessage = nil
        
        Debugger.log("开始读取文件内容: \(filePath)")
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                // iOS: 使用bookmark获取URL
                #if os(iOS)
                guard let fileURL = Config.shared.getAccessibleFileURL() else {
                    DispatchQueue.main.async {
                        self.errorMessage = "无法获取文件访问权限"
                        self.isLoading = false
                    }
                    Debugger.error("无法获取文件URL")
                    return
                }
                
                // 开始访问安全作用域资源
                let didStartAccessing = fileURL.startAccessingSecurityScopedResource()
                Debugger.log("📱 开始访问安全作用域资源: \(didStartAccessing)")
                defer {
                    if didStartAccessing {
                        fileURL.stopAccessingSecurityScopedResource()
                        Debugger.log("📱 停止访问安全作用域资源")
                    }
                }
                #else
                let fileURL = URL(fileURLWithPath: filePath)
                #endif
                
                let content = try String(contentsOf: fileURL, encoding: .utf8)
                
                let lines = content.components(separatedBy: "\n").filter { !$0.isEmpty }
                
                DispatchQueue.main.async {
                    self.fileContent = content
                    self.recordCount = lines.count
                    self.isLoading = false
                    
                    Debugger.success("文件读取成功")
                    Debugger.log("记录数: \(lines.count)")
                    Debugger.log("字节数: \(content.count)")
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                    
                    Debugger.error("文件读取失败: \(error.localizedDescription)")
                }
            }
        }
    }
}

#Preview {
    FileViewerView()
}


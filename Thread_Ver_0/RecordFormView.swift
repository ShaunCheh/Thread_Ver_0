//
//  RecordFormView.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/6.
//

import SwiftUI

struct RecordFormView: View {
    @ObservedObject var config = Config.shared
    
    @State private var selectedType: Record.RecordType = .cue
    @State private var detailText: String = ""
    @State private var selectedDate: Date = Date()  // 选中的日期时间
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @FocusState private var isDetailFocused: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            // 标题
            Text("记录表单")
                .font(.title)
                .fontWeight(.bold)
            
            // Type选择器 (cue/move)
            HStack(spacing: 0) {
                Button(action: {
                    selectedType = .cue
                }) {
                    Text("cue")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(selectedType == .cue ? Color.accentColor : Color.gray.opacity(0.2))
                        .foregroundColor(selectedType == .cue ? .white : .primary)
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    selectedType = .move
                }) {
                    Text("move")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(selectedType == .move ? Color.accentColor : Color.gray.opacity(0.2))
                        .foregroundColor(selectedType == .move ? .white : .primary)
                }
                .buttonStyle(.plain)
            }
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
            )
            
            // 日期时间选择器
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("时间:")
                        .font(.headline)
                    
                    Spacer()
                    
                    // 获取当前时间按钮
                    Button(action: {
                        selectedDate = Date()
                        Debugger.log("⏰ 已设置为当前时间")
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.arrow.circlepath")
                            Text("当前")
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.1))
                        .foregroundColor(.accentColor)
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
                
                // DatePicker（年月日时分秒）
                DatePicker(
                    "",
                    selection: $selectedDate,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                
                // 显示格式化后的时间字符串
                HStack {
                    Text("格式化: ")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(formatDateToRecordTime(selectedDate))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(4)
                }
            }
            .padding()
            .background(Color.gray.opacity(0.05))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
            )
            
            // Detail输入框
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Detail:")
                        .font(.headline)
                    
                    Spacer()
                    
                    #if os(iOS)
                    if isDetailFocused {
                        Button(action: {
                            isDetailFocused = false
                        }) {
                            Text("完成")
                                .font(.subheadline)
                                .foregroundColor(.accentColor)
                        }
                    }
                    #endif
                }
                
                #if os(macOS)
                TextEditor(text: $detailText)
                    .font(.body)
                    .frame(minHeight: 150)
                    .padding(8)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                #elseif os(iOS)
                TextEditor(text: $detailText)
                    .font(.body)
                    .frame(minHeight: 150)
                    .padding(8)
                    .background(Color(.systemGray6))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                    .focused($isDetailFocused)
                #endif
            }
            
            // Confirm按钮
            Button(action: {
                #if os(iOS)
                isDetailFocused = false // 收起键盘
                #endif
                handleConfirm()
            }) {
                Label("Confirm", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)
            
            Spacer()
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 400)
        #endif
        .alert(alertTitle, isPresented: $showingAlert) {
            Button("确定", role: .cancel) { }
        } message: {
            Text(alertMessage)
        }
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    isDetailFocused = false
                }
            }
        }
        #endif
    }
    
    // MARK: - Helper Functions
    
    /// 格式化日期为 Record 的 time 格式（yyyyMMdd_HHmmss）
    private func formatDateToRecordTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: date)
    }
    
    private func handleConfirm() {
        Debugger.log("=== 开始处理Confirm按钮点击 ===")
        
        // 检查是否选择了文件
        Debugger.log("检查是否选择了文件...")
        guard let filePath = config.selectedFilePath else {
            Debugger.error("未选择文件")
            alertTitle = "未选择文件"
            alertMessage = "请先选择一个文件来保存记录"
            showingAlert = true
            return
        }
        Debugger.success("文件已选择: \(filePath)")
        
        // 检查detail是否为空
        Debugger.log("检查detail内容...")
        Debugger.log("原始detail长度: \(detailText.count)")
        let trimmedDetail = detailText.trimmingCharacters(in: .whitespacesAndNewlines)
        Debugger.log("去除空白后的detail长度: \(trimmedDetail.count)")
        
        if trimmedDetail.isEmpty {
            Debugger.error("detail为空")
            alertTitle = "输入错误"
            alertMessage = "请输入详细信息"
            showingAlert = true
            return
        }
        Debugger.success("detail验证通过")
        
        // 创建记录（使用自定义时间）
        Debugger.log("创建记录...")
        Debugger.log("记录类型: \(selectedType.rawValue)")
        Debugger.log("记录时间: \(formatDateToRecordTime(selectedDate))")
        let record = Record(type: selectedType, detail: trimmedDetail, customDate: selectedDate)
        Debugger.success("记录创建成功，UUID: \(record.uuid)")
        Debugger.success("记录时间: \(record.time)")
        
        // 写入文件（双写：原文件 + defaultStore1.txt）
        Debugger.log("调用RecordFileWriter.appendRecordToMultipleLocations...")
        let result = RecordFileWriter.appendRecordToMultipleLocations(record, to: filePath)
        let testDefaultResult = RecordFileWriter.testiOSDefaultWrite(record)
        switch testDefaultResult {
        case .success:
            Debugger.success("=== 记录保存成功！===")
        case .failure(let error):
            Debugger.error("=== 记录保存失败！===")
            Debugger.error("错误: \(error.localizedDescription)")
        }
        
        switch result {
        case .success:
            Debugger.success("=== 记录保存成功！===")
            
            // 验证文件内容
            do {
                // iOS: 使用bookmark获取URL
                #if os(iOS)
                guard let fileURL = Config.shared.getAccessibleFileURL() else {
                    Debugger.error("验证时无法获取文件URL")
                    alertTitle = "保存成功"
                    alertMessage = "记录已成功追加到文件\n路径: \(filePath)"
                    showingAlert = true
                    detailText = ""
                    selectedType = .cue
                    return
                }
                
                // 开始访问安全作用域资源
                let didStartAccessing = fileURL.startAccessingSecurityScopedResource()
                defer {
                    if didStartAccessing {
                        fileURL.stopAccessingSecurityScopedResource()
                    }
                }
                #else
                let fileURL = URL(fileURLWithPath: filePath)
                #endif
                
                let content = try String(contentsOf: fileURL, encoding: .utf8)
                let lines = content.components(separatedBy: "\n").filter { !$0.isEmpty }
                Debugger.log("📄 文件验证 - 总行数: \(lines.count)")
                Debugger.log("📄 文件验证 - 总字节数: \(content.count)")
                Debugger.log("📄 文件验证 - 最后一行前缀: \(lines.last?.prefix(50) ?? "无")")
                
                alertTitle = "保存成功 ✅"
                alertMessage = """
                记录已成功追加到文件
                路径: \(filePath)
                当前共有 \(lines.count) 条记录
                文件大小: \(content.count) 字节
                """
            } catch {
                Debugger.error("验证文件时出错: \(error)")
                alertTitle = "保存成功"
                alertMessage = "记录已成功追加到文件\n路径: \(filePath)"
            }
            
            showingAlert = true
            
            // 清空表单
            Debugger.log("清空表单")
            detailText = ""
            selectedType = .cue
            selectedDate = Date()  // 重置为当前时间
            
        case .failure(let error):
            Debugger.error("=== 记录保存失败！===")
            Debugger.error("错误: \(error.localizedDescription)")
            alertTitle = "保存失败"
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
}

#Preview {
    RecordFormView()
}


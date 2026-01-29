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

    /// EventList Camera 持久化（单一真源）
    /// - 旧键兼容：eventlist_zoom_scale
    @AppStorage("eventlist_camera_scale") private var storedCameraScale: Double = 1.0
    @AppStorage("eventlist_camera_offset_x") private var storedCameraOffsetX: Double = 0.0
    @AppStorage("eventlist_camera_offset_y") private var storedCameraOffsetY: Double = 0.0
    @AppStorage("eventlist_zoom_scale") private var legacyZoomScale: Double = 1.0
    @AppStorage("eventlist_camera_migrated") private var cameraMigrated: Bool = false
    
    @State private var records: [Record] = []
    @State private var threads: [Thread] = []
    /// nil 表示“全部”
    @State private var selectedThreadUUID: String? = nil
    /// nil 表示“全部”
    @State private var selectedRecordType: Record.RecordType? = nil
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    private var filteredRecords: [Record] {
        records.filter { record in
            let threadOK: Bool = {
                guard let selected = selectedThreadUUID else { return true }
                return (record.threadRefs ?? []).contains(selected)
            }()
            
            let typeOK: Bool = {
                guard let selected = selectedRecordType else { return true }
                return record.type == selected
            }()
            
            return threadOK && typeOK
        }
    }

    private var eventListCameraBinding: Binding<EventListCamera> {
        Binding<EventListCamera>(
            get: {
                EventListCamera(
                    scale: CGFloat(storedCameraScale),
                    offset: CGPoint(x: storedCameraOffsetX, y: storedCameraOffsetY)
                )
            },
            set: { cam in
                let oldScale = storedCameraScale
                let oldX = storedCameraOffsetX
                let oldY = storedCameraOffsetY
                storedCameraScale = Double(cam.scale)
                storedCameraOffsetX = Double(cam.offset.x)
                storedCameraOffsetY = Double(cam.offset.y)

                // 证明用日志：当 camera 发生明显变化时记录（避免刷屏）
                if abs(storedCameraScale - oldScale) > 0.0005
                    || abs(storedCameraOffsetX - oldX) > 0.5
                    || abs(storedCameraOffsetY - oldY) > 0.5
                {
                    Debugger.log(
                        "📷 persistCamera(RecordList) | scale \(String(format: "%.4f", oldScale))→\(String(format: "%.4f", storedCameraScale)) | x \(String(format: "%.2f", oldX))→\(String(format: "%.2f", storedCameraOffsetX)) | y \(String(format: "%.2f", oldY))→\(String(format: "%.2f", storedCameraOffsetY))"
                    )
                }
            }
        )
    }
    
    var body: some View {
        VStack(spacing: 12) {
            // 标题和刷新按钮
            HStack {
                Picker("Thread", selection: $selectedThreadUUID) {
                    Text("全部").tag(String?.none)
                    ForEach(threads) { thread in
                        Text(thread.title).tag(String?.some(thread.uuid))
                    }
                }
                #if os(iOS)
                .pickerStyle(.menu)
                #else
                .pickerStyle(.menu)
                #endif
                .font(.title)
                .fontWeight(.bold)
                
                Picker("类型", selection: $selectedRecordType) {
                    Text("全部").tag(Record.RecordType?.none)
                    Text("cue").tag(Record.RecordType?.some(.cue))
                    Text("move").tag(Record.RecordType?.some(.move))
                }
                .pickerStyle(.menu)
                .font(.subheadline)
                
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
                // 使用 GeometryReader 获取可用区域
                GeometryReader { geometry in
                    let safeArea = geometry.safeAreaInsets
                    let availableWidth = geometry.size.width - safeArea.leading - safeArea.trailing
                    let availableHeight = geometry.size.height// - safeArea.top - safeArea.bottom
                    
                    ZStack(alignment: .topTrailing) {
                        // 显示 EventList（画布缩放）
                        #if os(iOS)
                        EventList(
                            records: filteredRecords,
                            threads: threads,
                            height: availableHeight,
                            scrollMultiplier: 1.0, // iOS: 触摸手势，1:1 响应
                            camera: eventListCameraBinding
                        )
                        #elseif os(macOS)
                        EventList(
                            records: filteredRecords,
                            threads: threads,
                            height: availableHeight,
                            scrollMultiplier: 10.0, // macOS: 触摸板/滚轮，10倍放大
                            camera: eventListCameraBinding
                        )
                        #endif
                        
                        // 缩放 HUD：百分比 + 复位
                        HStack(spacing: 10) {
                            Text("\(Int((storedCameraScale * 100).rounded()))%")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundColor(.secondary)
                            
                            Button("复位") {
                                storedCameraScale = 1.0
                                storedCameraOffsetX = 0.0
                                storedCameraOffsetY = 0.0
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.trailing, 12)
                        .padding(.top, 8)
                    }
                }
            }
        }
        .onAppear {
            Debugger.log("📋 RecordList视图出现")

            // 旧缩放键迁移到 Camera（只迁移一次）
            if !cameraMigrated {
                storedCameraScale = legacyZoomScale
                storedCameraOffsetX = 0.0
                storedCameraOffsetY = 0.0
                cameraMigrated = true
            }
            
            // 检查文件夹中的 defaultStore1.txt
            checkFolderFile()
            
            if let folderPath = config.selectedFolderPath {
                Debugger.log("📋 检测到已选择文件夹: \(folderPath)")
                loadThreads()
                loadRecords()
            } else {
                Debugger.log("📋 未选择文件夹，不加载记录")
            }
        }
    }
    
    private func loadThreads() {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ThreadStore.loadThreads()
            DispatchQueue.main.async {
                switch result {
                case .success(let loadedThreads):
                    self.threads = loadedThreads
                    // 若当前选择的 thread 已不存在，则回退到“全部”
                    if let selected = self.selectedThreadUUID,
                       !loadedThreads.contains(where: { $0.uuid == selected }) {
                        self.selectedThreadUUID = nil
                    }
                case .failure(let error):
                    Debugger.error("🧵 RecordList: 加载 Thread 失败: \(error.localizedDescription)")
                    self.threads = []
                    self.selectedThreadUUID = nil
                }
            }
        }
    }
    
    /// 检查文件夹中的 defaultStore1.txt
    private func checkFolderFile() {
        Debugger.log("📁 === 开始检查文件夹中的 defaultStore1.txt ===")
        
        guard let folderPath = config.selectedFolderPath else {
            Debugger.log("📁 未选择文件夹，跳过检查")
            return
        }
        
        Debugger.log("📁 已选择文件夹: \(folderPath)")
        
        // 获取文件夹 URL
        guard let folderURL = config.getAccessibleFolderURL() else {
            Debugger.error("📁 无法获取文件夹URL")
            return
        }
        
        // iOS & macOS: 开始访问安全作用域资源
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
        
        // 检查文件是否存在
        let fileExists = fileManager.fileExists(atPath: fileURL.path)
        if fileExists {
            Debugger.success("📁 ✅ 文件存在: defaultStore1.txt")
        } else {
            Debugger.log("📁 ❌ 文件不存在: defaultStore1.txt")
            Debugger.log("📁 === 检查完成 ===")
            return
        }
        
        // 检查文件是否可读
        let isReadable = fileManager.isReadableFile(atPath: fileURL.path)
        if isReadable {
            Debugger.success("📁 ✅ 文件可读")
        } else {
            Debugger.error("📁 ❌ 文件不可读（权限不足）")
            Debugger.log("📁 === 检查完成 ===")
            return
        }
        
        // 尝试获取文件属性
        do {
            let attributes = try fileManager.attributesOfItem(atPath: fileURL.path)
            if let fileSize = attributes[.size] as? Int64 {
                Debugger.log("📁 文件大小: \(fileSize) 字节")
            }
            if let modificationDate = attributes[.modificationDate] as? Date {
                let formatter = DateFormatter()
                formatter.dateStyle = .medium
                formatter.timeStyle = .medium
                Debugger.log("📁 最后修改时间: \(formatter.string(from: modificationDate))")
            }
        } catch {
            Debugger.error("📁 获取文件属性失败: \(error.localizedDescription)")
        }
        
        // 尝试读取文件内容（前100字符）
        do {
            let content = try String(contentsOf: fileURL, encoding: .utf8)
            Debugger.success("📁 ✅ 文件内容读取成功")
            Debugger.log("📁 文件内容字节数: \(content.count)")
            Debugger.log("📁 文件内容前100字符: \(String(content.prefix(100)))")
        } catch {
            Debugger.error("📁 ❌ 读取文件内容失败: \(error.localizedDescription)")
        }
        
        Debugger.log("📁 === 检查完成 ===")
    }
    
    /// 从文件夹中的 defaultStore1.txt 加载记录
    private func loadRecords() {
        Debugger.log("📋 === 开始加载记录列表 ===")
        
        guard let folderPath = config.selectedFolderPath else {
            Debugger.error("📋 未选择文件夹")
            errorMessage = "未选择文件夹"
            return
        }
        
        Debugger.log("📋 文件夹路径: \(folderPath)")
        
        isLoading = true
        errorMessage = nil
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                // 尝试刷新 threads（不影响 records 加载）
                let threadResult = ThreadStore.loadThreads()
                DispatchQueue.main.async {
                    if case .success(let loadedThreads) = threadResult {
                        self.threads = loadedThreads
                        if let selected = self.selectedThreadUUID,
                           !loadedThreads.contains(where: { $0.uuid == selected }) {
                            self.selectedThreadUUID = nil
                        }
                    }
                }
                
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
                
                // 检查文件是否存在
                let fileManager = Foundation.FileManager.default
                if !fileManager.fileExists(atPath: fileURL.path) {
                    Debugger.error("📋 文件不存在: \(fileURL.path)")
                    throw NSError(domain: "RecordList", code: -1, userInfo: [NSLocalizedDescriptionKey: "文件不存在: defaultStore1.txt"])
                }
                
                Debugger.log("📋 文件存在，开始读取")
                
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
                
                // Widget 同步（方案A）：把当前周7天热力图（cue/move）写入 App Group，供 Widget 绘制
                // File: Thread_Ver_0/RecordList.swift
                // Function: loadRecords()
                WidgetHeatmapWeekStore.syncCurrentWeekToAppGroup(records: loadedRecords)
                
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
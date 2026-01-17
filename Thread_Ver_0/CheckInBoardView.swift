//
//  CheckInBoardView.swift
//  Thread_Ver_0
//
//  “打卡”页面：从文件夹加载打卡模版，支持新增模版（选择线程）。
//

import SwiftUI
import Foundation

// MARK: - 数据模型（已在 Core/CheckInTemplates.swift 定义）
// CheckInTemplate: uuid, createdAt(ISO), thread(String), name(String)
// Thread: uuid, title, createdAt

// MARK: - 数据存取工具（本文件内使用）
fileprivate struct CheckInDataStore {
    static let templatesFileName = "checkInTemplates.json"
    static let threadsFileName = "Threads.json"
    
    static func loadTemplates() -> [CheckInTemplate] {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else { return [] }
        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }
        let fileURL = folderURL.appendingPathComponent(templatesFileName)
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode([CheckInTemplate].self, from: data)
            return decoded
        } catch {
            Debugger.log("📄 CheckInBoard: 模版读取失败或不存在，返回空数组 \(error.localizedDescription)")
            return []
        }
    }
    
    static func saveTemplates(_ templates: [CheckInTemplate]) {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else { return }
        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }
        let fileURL = folderURL.appendingPathComponent(templatesFileName)
        do {
            let data = try JSONEncoder().encode(templates)
            try data.write(to: fileURL, options: .atomic)
            Debugger.log("📄 CheckInBoard: 模版已保存，共 \(templates.count) 条")
        } catch {
            Debugger.error("📄 CheckInBoard: 模版保存失败 \(error.localizedDescription)")
        }
    }
    
    static func loadThreads() -> [Thread] {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else { return [] }
        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }
        let fileURL = folderURL.appendingPathComponent(threadsFileName)
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode([Thread].self, from: data)
            return decoded
        } catch {
            Debugger.log("📄 CheckInBoard: 线程读取失败或不存在，返回空数组 \(error.localizedDescription)")
            return []
        }
    }
}

// MARK: - 主视图
struct CheckInBoardView: View {
    @State private var templates: [CheckInTemplate] = []
    @State private var threads: [Thread] = []
    @State private var selectedTemplateID: String? = nil
    private let gridColumns: [GridItem] = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]
    @State private var todayCountsByThread: [String: Int] = [:]
    
    // 新模板弹窗
    @State private var showingAddSheet = false
    @State private var newTemplateName: String = ""
    @State private var newTemplateThreadUUID: String? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Group {
                Text("打卡模版")
                    .font(.headline)
                Picker("选择模版", selection: Binding(
                    get: { selectedTemplateID ?? "" },
                    set: { selectedTemplateID = $0.isEmpty ? nil : $0 }
                )) {
                    ForEach(templates) { tpl in
                        Text(templateDisplayName(tpl)).tag(tpl.id)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 320)
                
                if let current = templates.first(where: { $0.id == selectedTemplateID }) {
                    Text("当前: \(templateDisplayName(current))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else if templates.isEmpty {
                    Text("暂无模版，请新增")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding()
            .background(Color.gray.opacity(0.08))
            .cornerRadius(8)
            
            Button(action: { showingAddSheet = true }) {
                Label("新增模版", systemImage: "plus.circle.fill")
                    .font(.headline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
            
            // 模版网格（每行两个）
            Group {
                if templates.isEmpty {
                    Text("暂无模版")
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                } else {
                    LazyVGrid(columns: gridColumns, spacing: 12) {
                        ForEach(templates) { tpl in
                            Button(action: { createRecord(from: tpl) }) {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 8) {
                                        Text(tpl.name)
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                            .lineLimit(2)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        let count = todayCountsByThread[tpl.thread] ?? 0
                                        Text("\(count)")
                                            .font(.caption2).bold()
                                            .foregroundColor(.white)
                                            .frame(width: 22, height: 22)
                                            .background(
                                                Circle().fill(Color.orange)
                                            )
                                            .accessibilityLabel("今日打卡 \(count) 次")
                                    }
                                    Text(threadTitle(for: tpl.thread))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.gray.opacity(0.08))
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.gray.opacity(0.15), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            
            Spacer()
        }
        .padding()
        .onAppear {
            reloadData()
            refreshTodayCounts()
        }
        .sheet(isPresented: $showingAddSheet) {
            NavigationView {
                Form {
                    Section(header: Text("模版名称")) {
                        TextField("输入名称", text: $newTemplateName)
                    }
                    Section(header: Text("选择线程")) {
                        Picker("线程", selection: Binding(
                            get: { newTemplateThreadUUID ?? "" },
                            set: { newTemplateThreadUUID = $0 }
                        )) {
                            ForEach(threads) { th in
                                Text(th.title).tag(th.uuid)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }
                .navigationTitle("新增打卡模版")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showingAddSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") { addNewTemplate() }
                            .disabled(newTemplateName.trimmingCharacters(in: .whitespaces).isEmpty || newTemplateThreadUUID == nil)
                    }
                }
            }
        }
        .onChange(of: selectedTemplateID) { _ in
            refreshTodayCounts()
        }
    }
    
    private func reloadData() {
        templates = CheckInDataStore.loadTemplates()
        threads = CheckInDataStore.loadThreads()
        if selectedTemplateID == nil { selectedTemplateID = templates.first?.id }
        if newTemplateThreadUUID == nil { newTemplateThreadUUID = threads.first?.uuid }
    }
    
    private func templateDisplayName(_ tpl: CheckInTemplate) -> String {
        if let th = threads.first(where: { $0.uuid == tpl.thread }) {
            return "\(tpl.name) · 线程: \(th.title)"
        } else {
            return "\(tpl.name) · 线程: \(tpl.thread)"
        }
    }
    
    private func addNewTemplate() {
        let name = newTemplateName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let threadUUID = newTemplateThreadUUID else { return }
        let iso = ISO8601DateFormatter().string(from: Date())
        let newTpl = CheckInTemplate(uuid: UUID().uuidString, createdAt: iso, thread: threadUUID, name: name)
        templates.append(newTpl)
        CheckInDataStore.saveTemplates(templates)
        selectedTemplateID = newTpl.id
        // 重置输入
        newTemplateName = ""
        newTemplateThreadUUID = threads.first?.uuid
        showingAddSheet = false
    }
    
    private func threadTitle(for uuid: String) -> String {
        threads.first(where: { $0.uuid == uuid })?.title ?? uuid
    }
    
    /// 根据模板生成并追加一条 Record（move 类型）
    private func createRecord(from template: CheckInTemplate) {
        let record = Record(
            type: .move,
            detail: template.name,
            customDate: Date(),
            preceding: nil,
            attachments: nil,
            threadRefs: [template.thread]
        )
        Debugger.log("⏱️ CheckIn: 生成记录 uuid=\(record.uuid) time=\(record.time) type=\(record.type.rawValue) detail=\(record.detail) thread=\(template.thread)")
        let result = RecordFileWriter.appendRecordToFolderStore(record)
        switch result {
        case .success:
            Debugger.success("⏱️ CheckIn: 已写入 defaultStore1.txt")
            refreshTodayCounts()
        case .failure(let error):
            Debugger.error("⏱️ CheckIn: 写入失败 \(error.localizedDescription)")
        }
    }
    
    /// 统计今日各 thread 的打卡次数（按 time 的 yyyyMMdd 前缀，类型为 move）
    private func refreshTodayCounts() {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            todayCountsByThread = [:]
            return
        }
        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }
        let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
        do {
            let content = try String(contentsOf: fileURL, encoding: .utf8)
            guard let data = content.data(using: .utf8), !content.isEmpty else {
                todayCountsByThread = [:]
                return
            }
            let records = try JSONDecoder().decode([Record].self, from: data)
            let todayPrefix = todayYMD()
            var counts: [String: Int] = [:]
            for r in records where r.type == .move && r.time.hasPrefix(todayPrefix) {
                if let refs = r.threadRefs {
                    for ref in refs {
                        counts[ref, default: 0] += 1
                    }
                }
            }
            todayCountsByThread = counts
        } catch {
            Debugger.log("⏱️ 今日打卡计数读取失败: \(error.localizedDescription)")
            todayCountsByThread = [:]
        }
    }
    
    private func todayYMD() -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyyMMdd"
        return fmt.string(from: Date())
    }
    
    private var totalTodayCount: Int {
        todayCountsByThread.values.reduce(0, +)
    }
}

#Preview {
    CheckInBoardView()
}



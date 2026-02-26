import SwiftUI
#if os(iOS)
import UIKit
import PhotosUI
import UniformTypeIdentifiers
#endif

/// 记录编辑面板（系统 Sheet 容器）
/// 文件路径：Thread_Ver_0/RecordEditSheet.swift
/// 用途：在点击橙色圆圈后弹出，用于编辑该条 Record 的基础信息（仅演示：类型与详情）。
struct RecordEditSheet: View {
    let record: Record
    let onDone: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedType: Record.RecordType
    @State private var selectedDate: Date
    @State private var detailText: String
    @State private var attachments: [AttachmentRef]

    // 缩略图策略（运行时可切换；默认 onDemandC）
    @AppStorage(ThumbnailPolicyMode.userDefaultsKey) private var thumbnailModeRaw: String = ThumbnailPolicyMode.onDemandC.rawValue

    #if os(iOS)
    @State private var isPhotoPickerPresented: Bool = false
    @State private var isSecondsTimePickerPresented: Bool = false
    #endif

    @State private var isSaveErrorAlertPresented: Bool = false
    @State private var saveErrorMessage: String = ""
    
    init(record: Record, onDone: @escaping () -> Void) {
        self.record = record
        self.onDone = onDone
        _selectedType = State(initialValue: record.type)
        _selectedDate = State(initialValue: Self.parseRecordTime(record.time) ?? Date())
        _detailText = State(initialValue: record.detail)
        _attachments = State(initialValue: record.attachments ?? [])
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("基本信息")) {
                    HStack {
                        Text("UUID")
                        Spacer()
                        Text(record.uuid)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    #if os(iOS)
                    HStack {
                        Text("时间")
                        Spacer()
                        Button {
                            selectedDate = Date()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "clock.arrow.circlepath")
                                Text("复位")
                            }
                        }
                        .buttonStyle(.bordered)
                    }

                    Button {
                        isSecondsTimePickerPresented = true
                    } label: {
                        HStack {
                            Text("选择")
                            Spacer()
                            Text(formatDateToRecordTime(selectedDate))
                                .font(.footnote)
                                .foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $isSecondsTimePickerPresented) {
                        SecondsDateTimePickerSheet(selection: $selectedDate)
                    }
                    #else
                    HStack {
                        Text("时间")
                        Spacer()
                        Text(formatDateToRecordTime(selectedDate))
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    DatePicker(
                        "",
                        selection: $selectedDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .datePickerStyle(.compact)
                    .labelsHidden()
                    #endif
                    Picker("类型", selection: $selectedType) {
                        Text("cue").tag(Record.RecordType.cue)
                        Text("move").tag(Record.RecordType.move)
                    }
                    TextField("详情", text: $detailText, axis: .vertical)
                        .lineLimit(3, reservesSpace: true)
                }
                
                Section(header: Text("Thread 关联（只读预览）")) {
                    if let refs = record.threadRefs, !refs.isEmpty {
                        ForEach(refs, id: \.self) { ref in
                            Text(ref).font(.footnote)
                        }
                    } else {
                        Text("未关联 Thread").foregroundColor(.secondary)
                    }
                }
                
                Section(header: Text("附件")) {
                    HStack {
                        Text("数量: \(attachments.count)")
                            .foregroundColor(.secondary)
                        Spacer()
                        #if os(iOS)
                        Button {
                            pasteImageFromClipboard()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "photo.on.rectangle.angled")
                                Text("粘贴图片")
                            }
                        }
                        .buttonStyle(.bordered)

                        Button {
                            isPhotoPickerPresented = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "photo.on.rectangle")
                                Text("从相册选择")
                            }
                        }
                        .buttonStyle(.bordered)
                        .sheet(isPresented: $isPhotoPickerPresented) {
                            PhotoVideoPicker(selectionLimit: 0) { results in
                                handlePickedFromPhotoLibrary(results: results)
                            }
                        }
                        #endif
                    }
                }
            }
            .navigationTitle("编辑记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        saveEditsAndDismiss()
                    }
                }
            }
        }
        .alert("保存失败", isPresented: $isSaveErrorAlertPresented) {
            Button("确定", role: .cancel) { }
        } message: {
            Text(saveErrorMessage)
        }
    }
    
    // 保存改动到文件夹下 defaultStore1.txt，并关闭
    private func saveEditsAndDismiss() {
        switch persistEdits() {
        case .success:
            Debugger.success("🧵 记录保存成功 uuid=\(record.uuid)")
            onDone()
            dismiss()
        case .failure(let error):
            Debugger.error("🧵 记录保存失败: \(error.localizedDescription)")
            saveErrorMessage = error.localizedDescription
            isSaveErrorAlertPresented = true
        }
    }
    
    // 将当前编辑状态写回 defaultStore1.txt
    private func persistEdits() -> Result<Void, Error> {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            return .failure(NSError(domain: "RecordEdit", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法获取文件夹URL"]))
        }
        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
        let fm = FileManager.default
        
        do {
            var records: [Record] = []
            if fm.fileExists(atPath: fileURL.path) {
                let content = try String(contentsOf: fileURL, encoding: .utf8)
                if let data = content.data(using: .utf8), !content.isEmpty {
                    records = try JSONDecoder().decode([Record].self, from: data)
                }
            }
            // 定位并替换
            if let idx = records.firstIndex(where: { $0.uuid == record.uuid }) {
                let updated = Record(
                    uuid: record.uuid,
                    time: formatDateToRecordTime(selectedDate),
                    type: selectedType,
                    detail: detailText,
                    preceding: record.preceding,
                    attachments: attachments.isEmpty ? nil : attachments,
                    threadRefs: record.threadRefs
                )
                records[idx] = updated
            } else {
                // 若未找到，追加为新记录（容错）
                let updated = Record(
                    uuid: record.uuid,
                    time: formatDateToRecordTime(selectedDate),
                    type: selectedType,
                    detail: detailText,
                    preceding: record.preceding,
                    attachments: attachments.isEmpty ? nil : attachments,
                    threadRefs: record.threadRefs
                )
                records.append(updated)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(records)
            guard let jsonString = String(data: data, encoding: .utf8) else {
                return .failure(NSError(domain: "RecordEdit", code: -3, userInfo: [NSLocalizedDescriptionKey: "编码失败"]))
            }
            try jsonString.write(to: fileURL, atomically: true, encoding: .utf8)
            return .success(())
        } catch {
            return .failure(error)
        }
    }
    
    #if os(iOS)
    private func handlePickedFromPhotoLibrary(results: [PHPickerResult]) {
        guard !results.isEmpty else { return }
        let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
        let group = DispatchGroup()

        for r in results {
            let p = r.itemProvider
            if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                group.enter()
                p.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                    defer { group.leave() }
                    guard let data else {
                        Debugger.error("🖼️ 相册选择：读取图片失败: \(error?.localizedDescription ?? "unknown")")
                        return
                    }
                    guard let uiImage = UIImage(data: data),
                          let png = uiImage.pngData() else {
                        Debugger.error("🖼️ 相册选择：无法转换为 PNG")
                        return
                    }
                    let id = currentAttachmentID()
                    let save = ImageAttachmentService.shared.savePastedImage(imageData: png, timestamp: id, mode: mode)
                    switch save {
                    case .success(let imageId):
                        DispatchQueue.main.async { attachments.append(.image(id: imageId, ext: "png")) }
                    case .failure(let e):
                        Debugger.error("🖼️ 相册选择：保存图片失败: \(e.localizedDescription)")
                    }
                }
                continue
            }

            if p.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                group.enter()
                p.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, error in
                    defer { group.leave() }
                    guard let url else {
                        Debugger.error("🎞️ 相册选择：读取视频失败: \(error?.localizedDescription ?? "unknown")")
                        return
                    }
                    let id = currentAttachmentID()
                    let save = RecordFileWriter.saveVideo(from: url, timestamp: id)
                    switch save {
                    case .success(let ref):
                        DispatchQueue.main.async { attachments.append(ref) }
                    case .failure(let e):
                        Debugger.error("🎞️ 相册选择：保存视频失败: \(e.localizedDescription)")
                    }
                }
                continue
            }
        }

        group.notify(queue: .main) {
            Debugger.success("📷 相册选择完成：新增 \(results.count) 项，当前附件数=\(attachments.count)")
        }
    }

    // 从剪贴板粘贴图片到附件并立即保存文件（图片）
    private func pasteImageFromClipboard() {
        guard let image = UIPasteboard.general.image else {
            Debugger.log("🖼️ 剪贴板中没有图片")
            return
        }
        guard let pngData = image.pngData() else {
            Debugger.error("🖼️ 无法从剪贴板图片获取PNG数据")
            return
        }
        let timestamp = currentTimestamp()
        let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
        let saveResult = ImageAttachmentService.shared.savePastedImage(imageData: pngData, timestamp: timestamp, mode: mode)
        switch saveResult {
        case .success(let imageId):
            attachments.append(.image(id: imageId, ext: "png"))
            Debugger.success("🖼️ 粘贴图片已保存并加入附件: \(imageId)")
        case .failure(let error):
            Debugger.error("🖼️ 粘贴图片保存失败: \(error.localizedDescription)")
        }
    }
    #endif
    
    private func currentTimestamp() -> String {
        formatDateToRecordTime(Date())
    }

    /// 与“记录表单（RecordFormView）”保持一致：yyyyMMdd_HHmmss（en_US_POSIX）
    private func formatDateToRecordTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: date)
    }

    /// 解析 Record.time（yyyyMMdd_HHmmss）为 Date；失败返回 nil
    private static func parseRecordTime(_ time: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.date(from: time)
    }

    /// 附件ID：避免同秒冲突
    private func currentAttachmentID() -> String {
        let base = currentTimestamp()
        let suffix = String(format: "%04d", Int.random(in: 0...9999))
        return "\(base)_\(suffix)"
    }
}

#Preview {
    let sample = Record(type: .cue, detail: "示例详情", attachments: nil, threadRefs: nil)
    return RecordEditSheet(record: sample) {}
}

